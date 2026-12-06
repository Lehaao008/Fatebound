"""临时校验：把几种坏 JSON 造出来，跑 metrics-report.py，断言退出码。

用法：python handoff/T1/check-error-paths.py
只写 handoff/T1/_broken/ 下的临时文件，结束时删掉。
"""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tools" / "metrics-report.py"
GOOD = ROOT / "handoff" / "T1" / "synthetic-fixture.json"
WORK = ROOT / "handoff" / "T1" / "_broken"


def run(*paths: Path, extra: list[str] | None = None) -> int:
    argv = [sys.executable, str(SCRIPT), *[str(p) for p in paths], *(extra or [])]
    return subprocess.run(argv, cwd=ROOT, capture_output=True, text=True, encoding="utf-8").returncode


def main() -> int:
    WORK.mkdir(parents=True, exist_ok=True)
    doc = json.loads(GOOD.read_text(encoding="utf-8"))

    broken = json.loads(json.dumps(doc))
    broken["scenarios"].pop("S3_idle_jump")
    broken["scenarios"].pop("S4_sep600")
    broken["summary"].pop("M7")
    broken["scenarios"]["S1_fy"][5].pop("foot")
    broken["scenarios"]["S1_lg"][10]["tick"] = broken["scenarios"]["S1_lg"][9]["tick"]
    (WORK / "missing.json").write_text(json.dumps(broken, ensure_ascii=False), encoding="utf-8")
    (WORK / "invalid.json").write_text('{"meta": ', encoding="utf-8")
    (WORK / "array.json").write_text("[1,2,3]", encoding="utf-8")
    (WORK / "empty.json").write_text(
        json.dumps({"meta": {}, "scenarios": {}, "summary": {}}), encoding="utf-8"
    )

    cases = [
        ("截断的 JSON", run(WORK / "invalid.json"), 2),
        ("顶层是数组", run(WORK / "array.json"), 2),
        ("空场景", run(WORK / "empty.json", extra=["--out", str(WORK / "empty.md")]), 0),
        ("缺场景/缺字段", run(WORK / "missing.json", extra=["--out", str(WORK / "missing.md")]), 0),
        ("缺场景/缺字段 + --strict", run(WORK / "missing.json", extra=["--out", str(WORK / "missing.md"), "--strict"]), 1),
        ("三个输入", run(WORK / "a.json", WORK / "b.json", WORK / "c.json"), 2),
        ("正常样本 + --strict", run(GOOD, extra=["--out", str(WORK / "good.md"), "--strict"]), 0),
    ]

    failed = 0
    for name, got, want in cases:
        ok = got == want
        failed += 0 if ok else 1
        print(f"{'ok ' if ok else 'FAIL'} {name}: 退出码 {got}（期望 {want}）")

    for path in sorted(WORK.glob("*")):
        path.unlink()
    WORK.rmdir()
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
