"""Stage 14 Lane B: import the W1B-R2 art pack into the project.

Usage (from the worktree root):
    python tools/stage14-import-art-pack.py <pack_dir> [--check]

* sprites/*.png  -> assets/sprites/enhanced/
* vfx/*.png      -> assets/sprites/enhanced/
* landmarks/*.json -> data/landmarks/
* every atlas SHA-256 must match qc/VERIFICATION.txt and the landmark's own sha256
* writes data/config/stage14-art-lock.json (atlas -> sha256) for the runtime gate

--check only verifies an already imported tree and never writes.
"""
import hashlib
import json
import pathlib
import re
import sys

SPRITES = "assets/sprites/enhanced"
VFX = "assets/sprites/enhanced"
LANDMARKS = "data/landmarks"
LOCK = "data/config/stage14-art-lock.json"


def sha256(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def expected_from_verification(pack: pathlib.Path) -> dict:
    rows = {}
    pattern = re.compile(r"^(sprites|vfx)/(\S+\.png) .*sha256=([0-9a-f]{64})")
    for line in (pack / "qc" / "VERIFICATION.txt").read_text(encoding="utf8").splitlines():
        match = pattern.match(line)
        if match:
            rows["%s/%s" % (match.group(1), match.group(2))] = match.group(3)
    return rows


def main() -> int:
    pack = pathlib.Path(sys.argv[1]).resolve()
    check_only = "--check" in sys.argv[2:]
    root = pathlib.Path(__file__).resolve().parent.parent
    expected = expected_from_verification(pack)
    sources = {p.relative_to(pack).as_posix() for group in ("sprites", "vfx") for p in (pack/group).glob("*.png")}
    if not expected or sources != set(expected):
        raise SystemExit("R2 pack PNG set differs from VERIFICATION.txt")
    plan = []
    lock = {"pack": pack.name, "atlases": {}}
    failures = []
    for group in ("sprites", "vfx"):
        for source in sorted((pack / group).glob("*.png")):
            digest = sha256(source)
            key = "%s/%s" % (group, source.name)
            if expected.get(key) != digest:
                failures.append("%s sha256 %s != VERIFICATION %s" % (key, digest, expected.get(key)))
            marks_path = pack / "landmarks" / (source.stem + ".json")
            if not marks_path.is_file():
                failures.append("missing landmark %s" % marks_path.name)
            else:
                marks = json.loads(marks_path.read_text(encoding="utf8"))
                if marks.get("sha256") != digest:
                    failures.append("%s landmark sha256 %s != atlas %s" % (marks_path.name, marks.get("sha256"), digest))
                cells = int(marks["columns"]) * int(marks["rows"])
                if len(marks.get("landmarks", [])) != cells:
                    failures.append("%s landmark count %d != %d cells" % (marks_path.name, len(marks.get("landmarks", [])), cells))
            lock["atlases"][source.name] = digest
            plan.append((source, root / SPRITES / source.name))
            plan.append((marks_path, root / LANDMARKS / marks_path.name))
    for source, target in plan:
        if check_only:
            if not target.is_file():
                failures.append("worktree file missing: %s" % target.relative_to(root))
            elif source.suffix == ".json":
                if source.read_text(encoding="utf8") != target.read_text(encoding="utf8"):
                    failures.append("worktree landmark differs: %s" % target.relative_to(root))
            elif sha256(target) != sha256(source):
                failures.append("worktree copy differs: %s" % target.relative_to(root))
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(source.read_bytes())
    lock_path = root / LOCK
    if check_only:
        if json.loads(lock_path.read_text(encoding="utf8")) != lock:
            failures.append("art lock file differs from the pack")
    else:
        lock_path.write_text(json.dumps(lock, indent=2, ensure_ascii=False) + "\n", encoding="utf8", newline="\n")
    for line in failures:
        print("STAGE14_ART_IMPORT FAIL %s" % line)
    print("STAGE14_ART_IMPORT pack=%s atlases=%d landmarks=%d mode=%s failures=%d" % (
        pack.name, len(lock["atlases"]), len(lock["atlases"]), "check" if check_only else "copy", len(failures)))
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
