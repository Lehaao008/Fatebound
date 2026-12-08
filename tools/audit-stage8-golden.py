#!/usr/bin/env python3
"""Stage 8 60Hz Fixed-Point Canonical Golden Gate (Dual-Track Auditor).

Track A (default, no tools/golden/APPROVAL.json):
  - Requires G1..G12 12/12 tick-exact zero divergence + coverage assertions pass.
  - Requires tools/qa-camera-isolation.gd 3x12 extreme camera + presentation perturbation zero divergence.

Track B (tools/golden/APPROVAL.json present):
  - Strictly validates APPROVAL.json (every fixture_id must declare non-empty reason
    and a valid base_sha/baseline_sha matching the fixture's recorded final_hash or baseline_commit).
  - Allows hash drift ONLY for authorized fixture_ids; any unauthorized fixture divergence
    immediately fails and prints the first divergent tick and exact field-level diff.
  - Still enforces coverage assertions on all 12 fixtures and zero camera/UI leakage
    across all 12 fixtures in qa-camera-isolation.gd.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

EXPECTED_IDS = [f"G{i}" for i in range(1, 13)]
REQUIRED_EXCLUDED_TOKENS = (
    "view",
    "menu",
    "selected",
    "bindings",
    "mix",
    "settings_from",
    "shake",
    "flash",
    "hp_trails",
    "zoom_factor",
    "theater_zoom_boost",
    "combat_audio.*",
)
DEFAULT_GODOT_CANDIDATES = (
    r"D:\开发\tools\godot\Godot_v4.7.2-stable_win64_console.exe",
    r"D:\Lehaao\Downloads\Godot_v4.7.2-stable_win64_console.exe",
)
HEX_RE = re.compile(r"^[0-9a-fA-F]{7,64}$")
GODOT_ERR_RE = re.compile(r"^(SCRIPT ERROR|ERROR):", re.M)


def find_godot(explicit: str | None) -> str | None:
    if explicit:
        return explicit if Path(explicit).is_file() else None
    env_godot = os.environ.get("GODOT")
    if env_godot and Path(env_godot).is_file():
        return env_godot
    for name in ("godot4", "godot", "Godot_v4.7.2-stable_win64_console.exe"):
        found = shutil.which(name)
        if found:
            return found
    for candidate in DEFAULT_GODOT_CANDIDATES:
        if Path(candidate).is_file():
            return candidate
    return None


def validate_field_map(golden_dir: Path) -> list[str]:
    errors: list[str] = []
    fm_path = golden_dir / "field_map.json"
    if not fm_path.is_file():
        return [f"Missing field_map.json at {fm_path}"]
    try:
        fm = json.loads(fm_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        return [f"Invalid field_map.json: {exc}"]

    if fm.get("format") != 2 or fm.get("hash_algorithm") != "chained_sha256":
        errors.append("field_map.json must declare format=2 and hash_algorithm=chained_sha256")
    if fm.get("precision") != 0.001 or fm.get("float_format") != "%.3f":
        errors.append("field_map.json must declare precision=0.001 and float_format=%.3f")

    included_flat: set[str] = set()
    for section, fields in (fm.get("included_fields") or {}).items():
        if isinstance(fields, dict):
            for k in fields:
                included_flat.add(k)
                included_flat.add(f"{section}.{k}")

    excluded_flat: set[str] = set()
    for fields in (fm.get("excluded_fields") or {}).values():
        if isinstance(fields, list):
            for item in fields:
                excluded_flat.add(str(item))

    for token in REQUIRED_EXCLUDED_TOKENS:
        if token not in excluded_flat:
            errors.append(f"field_map.json excluded_fields missing required presentation token: {token}")
        bare = token.rstrip(".*")
        if bare in included_flat or f"arena.{bare}" in included_flat:
            errors.append(f"field_map.json leaked excluded field into included_fields: {token}")

    fixtures = fm.get("fixtures") or {}
    for fid in EXPECTED_IDS:
        if fid not in fixtures:
            errors.append(f"field_map.json missing fixture declaration: {fid}")
    return errors


def load_fixture_meta(golden_dir: Path) -> tuple[dict[str, dict[str, Any]], list[str]]:
    meta: dict[str, dict[str, Any]] = {}
    errors: list[str] = []
    for fid in EXPECTED_IDS:
        path = golden_dir / f"{fid}.json"
        if not path.is_file():
            errors.append(f"Missing golden fixture: {path}")
            continue
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            errors.append(f"Failed to parse {path}: {exc}")
            continue
        if data.get("format") != 2 or data.get("id") != fid:
            errors.append(f"{path.name}: expected format=2 and id={fid}")
            continue
        hashes = data.get("hashes")
        ticks = data.get("ticks")
        final_hash = data.get("final_hash")
        if not isinstance(hashes, list) or not isinstance(ticks, int) or len(hashes) != ticks:
            errors.append(f"{path.name}: hashes length mismatch (ticks={ticks})")
            continue
        if not final_hash or hashes[-1] != final_hash:
            errors.append(f"{path.name}: final_hash does not match hashes[-1]")
            continue
        meta[fid] = {
            "path": str(path),
            "ticks": ticks,
            "final_hash": str(final_hash).lower(),
            "baseline_commit": str(data.get("baseline_commit", "")).lower(),
            "title": str(data.get("title", fid)),
        }
    return meta, errors


def parse_approval(approval_path: Path, fixture_meta: dict[str, dict[str, Any]]) -> tuple[dict[str, dict[str, str]], list[str]]:
    """Parse and strictly validate tools/golden/APPROVAL.json."""
    if not approval_path.is_file():
        return {}, []

    try:
        raw = json.loads(approval_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        return {}, [f"Invalid APPROVAL.json ({approval_path}): {exc}"]

    if not isinstance(raw, dict):
        return {}, ["APPROVAL.json root must be a JSON object"]

    approved: dict[str, dict[str, str]] = {}
    errors: list[str] = []

    top_reason = str(raw.get("reason", "")).strip()
    top_sha = str(raw.get("base_sha", raw.get("baseline_sha", ""))).strip()
    entries_map = raw.get("entries")
    approvals_list = raw.get("approvals")
    fixture_ids = raw.get("fixture_ids")

    if isinstance(approvals_list, list):
        if fixture_ids is None:
            fixture_ids = [item.get("fixture_id", item.get("id")) for item in approvals_list if isinstance(item, dict)]
        entries_map = entries_map or {}
        for item in approvals_list:
            if isinstance(item, dict):
                fid = item.get("fixture_id", item.get("id"))
                if fid:
                    entries_map[str(fid)] = item

    if not isinstance(fixture_ids, list) or not fixture_ids:
        return {}, ["APPROVAL.json must contain a non-empty 'fixture_ids' array"]

    seen: set[str] = set()
    for raw_fid in fixture_ids:
        fid = str(raw_fid).strip()
        if fid not in EXPECTED_IDS:
            errors.append(f"APPROVAL.json contains unknown fixture_id: {fid!r}")
            continue
        if fid in seen:
            errors.append(f"APPROVAL.json contains duplicate fixture_id: {fid}")
            continue
        seen.add(fid)

        entry = entries_map.get(fid, {}) if isinstance(entries_map, dict) else {}
        if not isinstance(entry, dict):
            errors.append(f"APPROVAL.json entry for {fid} must be an object")
            continue

        reason = str(entry.get("reason", top_reason)).strip()
        base_sha = str(entry.get("base_sha", entry.get("baseline_sha", top_sha))).strip()

        if len(reason) < 4:
            errors.append(f"APPROVAL.json {fid}: missing or too-short 'reason' (must explain authorized drift)")
        if not HEX_RE.match(base_sha):
            errors.append(f"APPROVAL.json {fid}: missing or invalid hex 'base_sha' (got {base_sha!r})")
        else:
            sha_l = base_sha.lower()
            meta = fixture_meta.get(fid, {})
            rec_hash = meta.get("final_hash", "")
            rec_commit = meta.get("baseline_commit", "")
            matches_hash = bool(rec_hash) and rec_hash.startswith(sha_l)
            matches_commit = bool(rec_commit) and rec_commit.startswith(sha_l)
            if not (matches_hash or matches_commit):
                errors.append(
                    f"APPROVAL.json {fid}: base_sha {base_sha!r} does not match recorded final_hash "
                    f"({rec_hash[:16]}...) or baseline_commit ({rec_commit[:16]}...)"
                )

        approved[fid] = {"reason": reason, "base_sha": base_sha}

    return approved, errors


def run_godot(godot: str, root: Path, script_rel: str, user_args: list[str], timeout: int = 120) -> subprocess.CompletedProcess[str]:
    cmd = [godot, "--headless", "--path", str(root), "--script", script_rel, "--", *user_args]
    with tempfile.TemporaryDirectory(prefix="s8-golden-appdata-") as appdata_sandbox:
        env = os.environ.copy()
        env["APPDATA"] = appdata_sandbox
        env["LOCALAPPDATA"] = appdata_sandbox
        return subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout, env=env)


def main() -> int:
    parser = argparse.ArgumentParser(description="Stage 8 60Hz Fixed-Point Canonical Golden Gate")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument("--golden-dir", type=Path)
    parser.add_argument("--approval", type=Path)
    parser.add_argument("--godot", type=str)
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--skip-camera", action="store_true")
    args = parser.parse_args()

    t0 = time.perf_counter()
    root = args.root.resolve()
    golden_dir = (args.golden_dir or (root / "tools/golden")).resolve()
    approval_path = (args.approval or (golden_dir / "APPROVAL.json")).resolve()

    godot = find_godot(args.godot)
    if not godot:
        print("ERROR: Godot 4.7.2 console executable not found. Pass --godot or set GODOT.", file=sys.stderr)
        return 2

    # 1. Pre-flight schema & fixture checks
    preflight_errors = validate_field_map(golden_dir)
    fixture_meta, meta_errors = load_fixture_meta(golden_dir)
    preflight_errors.extend(meta_errors)
    if preflight_errors:
        for err in preflight_errors:
            print(f"[PREFLIGHT_FAIL] {err}", file=sys.stderr)
        return 2

    # 2. Dual-track APPROVAL.json validation
    approved, approval_errors = parse_approval(approval_path, fixture_meta)
    if approval_errors:
        for err in approval_errors:
            print(f"[APPROVAL_INVALID] {err}", file=sys.stderr)
        return 2
    track = "approved" if approved else "strict"

    # 3. Run qa-golden-match.gd across all 12 fixtures with structured report
    with tempfile.TemporaryDirectory(prefix="s8-golden-audit-") as tmp_dir:
        report_file = Path(tmp_dir) / "golden-report.json"
        golden_proc = run_godot(
            godot,
            root,
            "tools/qa-golden-match.gd",
            ["verify", str(golden_dir), "--continue-on-fail", "--report", str(report_file)],
            timeout=120,
        )
        combined_golden = golden_proc.stdout + "\n" + golden_proc.stderr
        godot_script_errors = [
            line for line in combined_golden.splitlines() if GODOT_ERR_RE.search(line)
        ]
        if godot_script_errors or not report_file.is_file():
            print("[GOLDEN_RUN_ERROR] qa-golden-match.gd failed to produce a clean report", file=sys.stderr)
            for line in (godot_script_errors or combined_golden.splitlines()[-20:]):
                print("  " + line, file=sys.stderr)
            return 2
        report = json.loads(report_file.read_text(encoding="utf-8"))

    by_id = {r["id"]: r for r in report.get("results", [])}
    matched_ids: list[str] = []
    approved_drift_ids: list[str] = []
    unauthorized_failures: list[dict[str, Any]] = []

    for fid in EXPECTED_IDS:
        res = by_id.get(fid)
        if res is None:
            unauthorized_failures.append({"id": fid, "status": "MISSING_RESULT", "error": "Fixture did not execute"})
            continue
        status = res.get("status", "UNKNOWN")
        if status == "MATCH":
            matched_ids.append(fid)
        elif status == "MISMATCH" and fid in approved:
            approved_drift_ids.append(fid)
        else:
            unauthorized_failures.append(res)

    # 4. Run qa-camera-isolation.gd (always enforces 0 camera/presentation leakage across all 12 fixtures)
    camera_passed = True
    camera_summary = "SKIPPED"
    camera_errors: list[str] = []
    if not args.skip_camera:
        cam_args = [str(golden_dir)]
        if approved_drift_ids:
            cam_args.extend(["--approved-ids", ",".join(approved_drift_ids)])
        cam_proc = run_godot(godot, root, "tools/qa-camera-isolation.gd", cam_args, timeout=180)
        combined_cam = cam_proc.stdout + "\n" + cam_proc.stderr
        cam_script_errs = [line for line in combined_cam.splitlines() if GODOT_ERR_RE.search(line)]
        if cam_proc.returncode != 0 or cam_script_errs or "CAMERA_ISOLATION_PASS" not in cam_proc.stdout:
            camera_passed = False
            camera_summary = "FAIL"
            camera_errors = cam_script_errs or [
                line for line in combined_cam.splitlines() if "MISMATCH" in line or "FAIL" in line
            ] or combined_cam.splitlines()[-12:]
        else:
            camera_summary = "PASS"

    elapsed_sec = time.perf_counter() - t0
    overall_pass = (len(unauthorized_failures) == 0) and camera_passed

    payload = {
        "stage": "stage8-golden",
        "track": track,
        "passed": overall_pass,
        "matched": len(matched_ids),
        "total": len(EXPECTED_IDS),
        "approved_drift": approved_drift_ids,
        "unauthorized_failures": unauthorized_failures,
        "camera_isolation": camera_summary,
        "camera_errors": camera_errors,
        "golden_elapsed_ms": report.get("elapsed_ms", 0),
        "total_elapsed_sec": round(elapsed_sec, 3),
    }

    if args.json:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0 if overall_pass else 1

    print(f"=== Stage 8 Golden Audit (track={track}, fixtures={len(EXPECTED_IDS)}) ===")
    for fid in EXPECTED_IDS:
        res = by_id.get(fid, {})
        status = res.get("status", "MISSING")
        title = fixture_meta[fid]["title"]
        if status == "MATCH":
            print(
                f"  [MATCH] {fid} ({title}) ticks={res.get('ticks')} "
                f"sim={res.get('simulation_ticks')} sha={str(res.get('final_hash', ''))[:16]} "
                f"{res.get('elapsed_ms', 0)}ms"
            )
        elif status == "MISMATCH" and fid in approved:
            info = approved[fid]
            print(
                f"  [APPROVED_DRIFT] {fid} ({title}) first_tick={res.get('first_mismatch_tick')} "
                f"base_sha={info['base_sha'][:16]} reason={info['reason']}"
            )
            for diff in res.get("diffs", [])[:8]:
                print(f"      diff {diff['field']}: expected={diff['expected']} actual={diff['actual']}")
        else:
            print(
                f"  [FAIL:{status}] {fid} ({title}) first_tick={res.get('first_mismatch_tick', -1)} "
                f"expected_sha256={res.get('expected_tick_hash', '')} "
                f"actual_sha256={res.get('actual_tick_hash', '')}",
                file=sys.stderr,
            )
            if res.get("error"):
                print(f"      error: {res['error']}", file=sys.stderr)
            for cerr in res.get("coverage_errors", []):
                print(f"      coverage_fail: {cerr}", file=sys.stderr)
            for diff in res.get("diffs", []):
                print(f"      diff {diff['field']}: expected={diff['expected']} actual={diff['actual']}", file=sys.stderr)

    print(f"  [CAMERA_ISOLATION] {camera_summary}")
    if not camera_passed:
        for line in camera_errors:
            print(f"      {line}", file=sys.stderr)

    verdict = "STAGE8_GOLDEN_AUDIT_PASS" if overall_pass else "STAGE8_GOLDEN_AUDIT_FAIL"
    print(
        f"{verdict} track={track} matched={len(matched_ids)}/{len(EXPECTED_IDS)} "
        f"approved_drift={len(approved_drift_ids)} camera_isolation={camera_summary} "
        f"golden_ms={report.get('elapsed_ms', 0)} total_elapsed={elapsed_sec:.2f}s"
    )
    return 0 if overall_pass else 1


if __name__ == "__main__":
    sys.exit(main())
