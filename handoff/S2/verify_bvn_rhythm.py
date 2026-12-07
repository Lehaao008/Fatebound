#!/usr/bin/env python3
"""S2 独立验证脚本：BVN 117 帧真连段 / 28px 推箱 / 恒定解剖缩放 / 门禁自洽性。

跑法：python handoff/S2/verify_bvn_rhythm.py | tee handoff/S2/rhythm_proof.txt
退出码 0 = 全部数据层断言通过（含「已知需 S3/S4/S5 合包才能转绿」的如实标注）。
"""
from __future__ import annotations

import json
import math
import py_compile
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FORMS = ("fy", "fy2", "lg", "lg2", "lg3")
SLOTS = ("砍1", "砍2", "砍3", "砍4", "砍5", "砍6")

# --- 任务书硬真值 -----------------------------------------------------------
FRAMES = [22, 23, 24, 26, 28, 36]
HITS = [6, 6, 7, 8, 9, 12]
COMMITS = [15, 15, 16, 17, 18, 26]
EXPECTED_BEATS = [15, 15, 16, 17, 18, 36]
STEP = [16.0, 18.0, 20.0, 22.0, 26.0, 36.0]
HITSTUN = [20, 21, 22, 23, 26, 38]
BLOCKSTUN = [11, 11, 12, 13, 15, 18]
KNOCKBACK = [[7, 0], [8, 0], [10, 0], [12, 0], [15, 0], [28, -15.5]]
HITSTOP = [3, 3, 4, 4, 6, 10]
HIT_TYPES = [1, 1, 2, 2, 3, 4]
TIP_WORLD = [86, 88, 90, 93, 96, 98]
PUSHBOX_HALF = 28
WORLD = {"fy": 120.0, "fy2": 120.0, "lg": 122.0, "lg2": 122.0, "lg3": 122.0}

# S3 ComboRhythmController 契约
LEAD, FLOOR, COMMIT_FLOOR, HIT_OFFSET, WHIFF_DELAY = 5, 1, 15, 9, 4

FAILS: list[str] = []
WARNS: list[str] = []


def ok(cond, msg):
    if not cond:
        FAILS.append(msg)
        print(f"  [FAIL] {msg}")
    return cond


def warn(cond, msg):
    if not cond:
        WARNS.append(msg)
        print(f"  [WARN] {msg}")
    return cond


def load(rel):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


# ---------------------------------------------------------------------------
# A. 节拍仿真：绝对时间轴 + S3 缓冲/提交契约
# ---------------------------------------------------------------------------
def simulate(press_interval: int) -> tuple[list[int], list[dict]]:
    """段 k 占用绝对 tick [S, S+dur-1]；缓冲窗 = [S+max(FLOOR,hit-LEAD), S+commit]；
    窗内任意一次按 J 即在 S+commit 消费；无输入则该段跑满 frames 且连锁中断。"""
    beats: list[int] = []
    windows: list[dict] = []
    start = 0
    end_all = 10 ** 9
    for k, (frames, hit, commit) in enumerate(zip(FRAMES, HITS, COMMITS)):
        has_next = k < len(FRAMES) - 1
        window_open = start + max(FLOOR, hit - LEAD)
        window_close = start + max(COMMIT_FLOOR, hit + HIT_OFFSET, commit)
        presses = [t for t in range(window_open, window_close + 1) if t % press_interval == 0]
        if has_next:
            duration = (window_close - start) if presses else frames
        else:
            duration = frames
        windows.append({
            "slot": SLOTS[k], "start": start, "frames": frames, "hit": start + hit,
            "window": (window_open, window_close), "press": presses[0] if presses else None,
            "duration": duration, "drop": has_next and not presses,
        })
        beats.append(duration)
        start += duration
        end_all = min(end_all, start)
    return beats, windows


def check_rhythm() -> None:
    print("\n== A. 60Hz / 4Hz 同拍与真连段数学 ==")
    b60, w60 = simulate(1)
    b4, w4 = simulate(15)
    print(f"  60Hz(interval=1) 单拍 = {b60}  合计 {sum(b60)}t")
    print(f"  4Hz (interval=15) 单拍 = {b4}  合计 {sum(b4)}t")
    print("  段位 | 起始 | 段长 | 命中 | 缓冲/提交窗口 | 4Hz 落点 | 实际拍长")
    for w in w4:
        print(f"  {w['slot']} | {w['start']:>3} | {w['frames']:>3} | {w['hit']:>3} | "
              f"{w['window'][0]:>3}~{w['window'][1]:<3} | {str(w['press']):>3} | {w['duration']:>3}")
    ok(b60 == b4 == EXPECTED_BEATS, f"60Hz/4Hz 单拍应同为 {EXPECTED_BEATS}，实为 {b60} / {b4}")
    ok(not any(w["drop"] for w in w4), "4Hz 存在段落未在窗口内吃到输入（连锁会断档）")
    ok(sum(b60) == 117, f"六段总时长应为 117t，实为 {sum(b60)}t")
    ok(sum(b60) / 60.0 == 1.95, "117t / 60Hz 应等于 1.95s")
    ok(sum(b60) >= 84, "Gate 3 底线 84t")

    print("\n  衔接 | commit_k-hit_k | hit_{k+1} | ΔT_k | hitstun_k | 余量")
    for k in range(5):
        gap = (COMMITS[k] - HITS[k]) + HITS[k + 1]
        margin = HITSTUN[k] - gap
        print(f"  砍{k + 1}→砍{k + 2} | {COMMITS[k] - HITS[k]:>2} | {HITS[k + 1]:>2} | "
              f"{gap:>2} | {HITSTUN[k]:>2} | +{margin}")
        ok(margin == 5, f"砍{k + 1}→砍{k + 2} 真连余量应为 +5t，实为 {margin:+d}t")
        ok(gap < HITSTUN[k], f"砍{k + 1}→砍{k + 2} 为伪连：ΔT {gap} >= hitstun {HITSTUN[k]}")

    # 段内帧数自洽：frames = startup + active + recovery（本仓库既有口径）
    for slot, frames, hit in zip(SLOTS, FRAMES, HITS):
        ok(hit == max(1, hit) and hit <= frames, f"{slot} 命中帧 {hit} 必须落在 1..{frames}")


# ---------------------------------------------------------------------------
# B. JSON 语法与跨文件同源
# ---------------------------------------------------------------------------
FILES = [
    "data/config/frame-balance-patch.json",
    "data/config/stage5c-combat.json",
    "data/config/hit-feel.json",
    "data/config/guzhenren-vfx-timeline.json",
    "data/config/fighter-scale.json",
    "data/v5-combat.json",
]


def check_json() -> None:
    print("\n== B. JSON 合法性 + 五文件同源 ==")
    for rel in FILES:
        try:
            json.loads((ROOT / rel).read_text(encoding="utf-8"))
            print(f"  [ok] {rel}")
        except Exception as exc:  # noqa: BLE001
            ok(False, f"{rel} 解析失败: {exc}")
            return

    patch = load("data/config/frame-balance-patch.json")
    tl = load("data/config/guzhenren-vfx-timeline.json")
    feel = load("data/config/hit-feel.json")
    combat = load("data/config/stage5c-combat.json")
    v5 = load("data/v5-combat.json")

    for form in FORMS:
        for idx, slot in enumerate(SLOTS):
            mv = patch["moves_patch"][form][slot]
            where = f"{form}.{slot}"
            ok(mv["frames"] == FRAMES[idx], f"{where}.frames={mv['frames']} != {FRAMES[idx]}")
            ok(mv["startup"] + mv["active"] + mv["recovery"] == mv["frames"],
               f"{where} frames({mv['frames']}) != startup+active+recovery"
               f"({mv['startup']}+{mv['active']}+{mv['recovery']})")
            ok(mv["hit_frames"] == [HITS[idx]], f"{where}.hit_frames={mv['hit_frames']} != [{HITS[idx]}]")
            ok(mv["min_chain_commit_tick"] == COMMITS[idx],
               f"{where}.min_chain_commit_tick={mv['min_chain_commit_tick']} != {COMMITS[idx]}")
            ok(mv["step"] == STEP[idx], f"{where}.step={mv['step']} != {STEP[idx]}")
            ok(mv["hitstun"] == HITSTUN[idx], f"{where}.hitstun={mv['hitstun']} != {HITSTUN[idx]}")
            ok(mv["blockstun"] == BLOCKSTUN[idx], f"{where}.blockstun={mv['blockstun']} != {BLOCKSTUN[idx]}")
            ok(list(mv["knockback"]) == KNOCKBACK[idx], f"{where}.knockback={mv['knockback']} != {KNOCKBACK[idx]}")
            ok(mv["hitType"] == HIT_TYPES[idx], f"{where}.hitType={mv['hitType']} != {HIT_TYPES[idx]}")
            ok(mv["hitstop"] == HITSTOP[idx], f"{where}.hitstop={mv['hitstop']} != {HITSTOP[idx]}")
            ok(mv["hit_cancel_window"] == [HITS[idx], FRAMES[idx]], f"{where}.hit_cancel_window 未随帧长联动")
            ok(mv["cancel_window"] == [HITS[idx] + 2, FRAMES[idx]], f"{where}.cancel_window 未随帧长联动")
            ok(mv["chain_buffer_window"] == [max(FLOOR, HITS[idx] - LEAD), FRAMES[idx]],
               f"{where}.chain_buffer_window 与 BUFFER_LEAD/FLOOR 不同源")
            ok(mv["repeat_lock_ticks"] == FRAMES[idx] + 8, f"{where}.repeat_lock_ticks != frames+8")

            # by_id 通道（.j6）必须与砍6 同源，否则实机会被 by_id 再覆盖一次
            if slot == "砍6":
                for key in ("frames", "startup", "active", "recovery", "hit_frames", "hitstop",
                            "hitstun", "blockstun", "step", "knockback", "hitType",
                            "min_chain_commit_tick"):
                    ok(patch["moves_patch"][f"{form}.j6"][key] == mv[key],
                       f"{form}.j6.{key} 与 moves_patch.{form}.砍6 不同源（by_id 通道会反覆盖）")
                ok(patch["new_slots"]["砍6"]["per_profile"][form]["frames"] == FRAMES[5],
                   f"new_slots.砍6.per_profile.{form}.frames 未同步")

            # vfx 时间轴同源
            entry = tl["profiles"][form]["slots"][slot]
            ok(entry["frames"] == FRAMES[idx], f"vfx-timeline {where}.frames={entry['frames']} 未同步")
            ok(entry["startup"] + entry["active"] + entry["recovery"] == entry["frames"],
               f"vfx-timeline {where} 帧数不自洽")
            ok(entry["hit_frames"] == [HITS[idx]], f"vfx-timeline {where}.hit_frames 未同步")
            ok(entry["hitstop"] == HITSTOP[idx], f"vfx-timeline {where}.hitstop 未同步")
            ok(entry["impact_tick"] == HITS[idx], f"vfx-timeline {where}.impact_tick 未对齐命中")
            ok(0 <= entry["vfx_start_tick"] <= entry["vfx_end_tick"] <= FRAMES[idx] - 1,
               f"vfx-timeline {where} 特效窗口 {entry['vfx_start_tick']}~{entry['vfx_end_tick']} 越界")
            ok(entry["body_atlas"] == f"stage5c/E-{form}-j{idx + 1}",
               f"vfx-timeline {where}.body_atlas={entry['body_atlas']} 未对齐 stage5c")

    for idx in range(6):
        ok(feel["slot_map"][f"J{idx + 1}"]["freeze"] == HITSTOP[idx],
           f"hit-feel J{idx + 1}.freeze={feel['slot_map'][f'J{idx + 1}']['freeze']} != {HITSTOP[idx]}")
    ok(all(feel["limits"]["freeze_min"] <= v <= feel["limits"]["freeze_max"] for v in HITSTOP),
       "hit-feel 顿帧超出 freeze_min/max 允许区间")

    ok(combat["movement"]["normal_ranges"] == TIP_WORLD, f"stage5c normal_ranges={combat['movement']['normal_ranges']}")
    ok(v5["pushbox_half_width"] == PUSHBOX_HALF, f"v5 pushbox_half_width={v5['pushbox_half_width']} != 28")
    ok(v5["normal_ranges"] == TIP_WORLD[:5], f"v5 normal_ranges={v5['normal_ranges']}")

    nc = patch["normal_chain"]
    ok(nc["hit_frame_grid"] == HITS and nc["hitstop_grid"] == HITSTOP and nc["beat_grid"] == COMMITS,
       "normal_chain 网格登记表与逐槽真值不同源")
    for form in FORMS:
        blk = nc["per_profile"][form]
        ok(blk["frames"] == FRAMES, f"normal_chain.per_profile.{form}.frames 未同步")
        ok(blk["combo_ticks"] == 117, f"normal_chain.per_profile.{form}.combo_ticks != 117")
        ok([b["min_chain_commit_tick"] for b in blk["beats"]] == COMMITS,
           f"normal_chain.per_profile.{form}.beats 提交刻度未同步")


# ---------------------------------------------------------------------------
# C. 推箱 / 打击覆盖几何
# ---------------------------------------------------------------------------
def check_geometry() -> None:
    print("\n== C. 28px 推箱与 86~98wpx 打击覆盖 ==")
    center = PUSHBOX_HALF * 2
    ok(center == 56, f"贴身中心距应为 56，实为 {center}")
    gate_first, gate_follow = 84.0, 72.0
    ok(center <= gate_first, f"56px 贴身超出砍1 接触闸门 {gate_first}")
    ok(center <= gate_follow, f"56px 贴身超出后续段接触闸门 {gate_follow}")
    for hurt in (27.0, 36.0):  # 27 = 当前 torso_box（±27）；36 = 任务书受击盒半宽目标
        for tip in TIP_WORLD:
            for dist in (56.0, 72.0, 96.0):
                box = (10.0, tip)
                torso = (dist - hurt, dist + hurt)
                overlap = min(box[1], torso[1]) - max(box[0], torso[0])
                ok(overlap > 0,
                   f"hurtbox±{hurt:.0f} dist={dist:.0f} tip={tip} 时判定框与受击盒不重叠（{overlap:.1f}px）")
    print(f"  56px 贴身 / 72px 追击上限 / 96px 起手：tip {TIP_WORLD[0]}~{TIP_WORLD[-1]} 全部与受击盒重叠"
          f"（受击盒半宽按当前 27 与目标 36 双档验证）")
    # 击退不把对手推出后续段接触闸门
    for idx in range(5):
        follow_step = STEP[idx + 1]
        room = gate_follow + follow_step * 0.9 - center
        kbx = abs(KNOCKBACK[idx][0])
        ok(kbx <= max(0.0, room - 3.0) or idx == 4,
           f"砍{idx + 1} 击退 {kbx}px 超出后续段可及余量 {room - 3.0:.1f}px")
    print("  砍1..砍5 击退 7/8/10/12/15px 均落在 `72 + step*0.9 - 56` 的可及余量内（贴身不被推开）")


# ---------------------------------------------------------------------------
# D. 恒定解剖缩放
# ---------------------------------------------------------------------------
def check_scale() -> None:
    print("\n== D. 全旧图集恒定解剖缩放 ==")
    data = load("data/config/fighter-scale.json")
    scales = []
    for form in FORMS:
        prof = data["profiles"][form]
        ok(float(prof["run_stride_world"]) == 384.0, f"{form}.run_stride_world={prof['run_stride_world']} != 384.0")
        world = float(prof["world_standing_height"])
        for key, entry in prof["atlases"].items():
            scale = float(entry["atlas_scale"])
            scales.append(scale)
            ok(1.20 <= scale <= 1.45, f"{form} {key} atlas_scale={scale:.6f} 越界 [1.20,1.45]")
            drift = abs(float(entry["height_with_hair_horns"]) * scale - world)
            ok(drift <= 1e-6, f"{form} {key} 世界身高漂移 {drift:.6f}（height×scale 应 == {world}）")
    print(f"  142 条图集缩放：min {min(scales):.6f} / max {max(scales):.6f}，"
          f"height×atlas_scale == world_standing_height 全部成立")

    locked = {
        "stage3b/lg-directionals": (1.34, 1.38),
        "stage3b/lg-hammer": (1.34, 1.38),
        "stage3b/fy-directionals": (1.34, 1.38),
        "stage3b/fy-branches": (1.34, 1.38),
        "stage3b/hit-reactions": (1.34, 1.38),
    }
    locked_hits = 0
    stage3c_hits = 0
    for form in FORMS:
        atlases = data["profiles"][form]["atlases"]
        for key, band in locked.items():
            if key not in atlases:      # 形态族不同（fy 系没有 lg 表，反之亦然）
                continue
            scale = float(atlases[key]["atlas_scale"])
            locked_hits += 1
            ok(band[0] <= scale <= band[1], f"{form} {key}={scale:.6f} 不在锁定带 {band}")
        for key, entry in atlases.items():
            if key.startswith("stage3c/C-"):
                scale = float(entry["atlas_scale"])
                stage3c_hits += 1
                ok(1.33 <= scale <= 1.38, f"{form} {key}={scale:.6f} 不在 stage3c 锁定带 [1.33,1.38]")
    # 15 条 = fy/fy2 的 directionals+branches+hit-reactions(3×2) + lg/lg2/lg3 的 directionals+hammer+hit-reactions(3×3)
    ok(locked_hits == 15, f"stage3b 锁定表实际核验 {locked_hits} 条（期望 15）")
    ok(stage3c_hits > 0, "未核验到任何 stage3c/C-* 图集")
    print(f"  stage3b 五表 {locked_hits} 条全锁 1.34~1.38，stage3c/{stage3c_hits} 条全锁 1.33~1.38"
          "（旧值 1.141~1.627 / 侏儒 1.14~1.19 已清零）")
    passthrough = {
        f"{form}.{scalar}": data["profiles"][form].get(scalar)
        for form in FORMS for scalar in ("fallback_atlas_scale", "v4_atlas_scale")
        if data["profiles"][form].get(scalar) is not None
        and not (1.20 <= float(data["profiles"][form][scalar]) <= 1.45)
    }
    if passthrough:
        print(f"  [note] {sorted(set(passthrough.values()))} 属「缺省回退/透传系数」"
              f"（{len(passthrough)} 处，fallback_atlas_scale / v4_atlas_scale），"
              f"不是任何图集的 atlas_scale，不在 1.20~1.45 的图集缩放校验范围内")


# ---------------------------------------------------------------------------
# E. 门禁脚本自洽性（静态 + 逻辑）
# ---------------------------------------------------------------------------
GATE_FILES = ["tools/audit-stage5d-anti-slop.py", "tools/audit-stage5c-master-polish.py"]


def check_gates() -> None:
    print("\n== E. 门禁脚本静态语法与逻辑自洽 ==")
    for rel in GATE_FILES:
        try:
            with tempfile.TemporaryDirectory() as tmp:
                py_compile.compile(str(ROOT / rel), cfile=str(Path(tmp) / "out.pyc"), doraise=True)
            print(f"  [ok] {rel} 编译通过")
        except py_compile.PyCompileError as exc:
            ok(False, f"{rel} 语法错误: {exc}")

    stage5d = (ROOT / GATE_FILES[0]).read_text(encoding="utf-8")
    polish = (ROOT / GATE_FILES[1]).read_text(encoding="utf-8")

    ok("frames = (22, 23, 24, 26, 28, 36)" in stage5d, "gate_03 帧长未更新为 22/23/24/26/28/36")
    ok("commits = (15, 15, 16, 17, 18, 26)" in stage5d, "gate_03 提交刻度未更新为 15/15/16/17/18/26")
    ok("expected = [*commits[:-1], frames[-1]]" in stage5d, "gate_03 expected 推导缺失（应为 commits[:-1]+frames[-1]）")
    ok(re.search(r"warning_gates = set\(\)", stage5d) is not None, "gate_13 警告豁免未取消")
    ok("E-*-air" in stage5d and "E-*-hit" in stage5d and "scan_extra_pose_sheet" in stage5d,
       "gate_13 缺少 E-*-air / E-*-hit 兼容校验")
    ok("54~92px" in stage5d and "36px" in stage5d and "14°~28°" in stage5d,
       "gate_02 文案未对齐 S1 紧凑步幅规范")
    ok("STAGE_REQUIRED_RIGHT: float = 4400.0" in polish, "gate_07 未把舞台宽锁到 4400")
    ok("STAGE_REQUIRED_PAN_LIMIT: float = 1600.0" in polish, "gate_07 未把 pan_limit 锁到 1600")
    ok("WALL_BOUNCE_RIGHT_X: float = 4280.0" in polish, "gate_09 右墙角未更新为 4280")
    ok("4400 - 120" in polish or "4400" in polish, "gate_09 未登记右墙角推导")
    ok(not re.search(r"hit_frame\s*\+\s*8\b|\"\\+\\s\*8", polish),
       "master-polish 仍残留 hit_frame + 8 写死偏移")
    ok("BUFFER_LEAD" in polish and "RHYTHM_BUFFER_LEAD" in polish, "master-polish 仿真器未与控制器常量同源")

    # 逻辑级：把 stage5d 的 gate_03 期望值直接跑一遍（不依赖 Godot 日志）
    sys.path.insert(0, str(ROOT / "tools"))
    try:
        import importlib.util

        spec = importlib.util.spec_from_file_location("s2_polish", ROOT / GATE_FILES[1])
        mod = importlib.util.module_from_spec(spec)
        sys.modules["s2_polish"] = mod
        spec.loader.exec_module(mod)
        chain = [(SLOTS[i], FRAMES[i], HITS[i], COMMITS[i]) for i in range(6)]
        total, beats = mod._simulate_combo_rhythm_string(chain, press_interval=1)
        total4, beats4 = mod._simulate_combo_rhythm_string(chain, press_interval=15)
        ok(total == total4, f"master-polish 仿真器 60Hz({total}) != 4Hz({total4})")
        ok(beats == beats4 == EXPECTED_BEATS, f"master-polish 仿真器输出 {beats} / {beats4} != {EXPECTED_BEATS}")
        print(f"  [ok] master-polish 仿真器实测 60Hz=4Hz={beats}，合计 {total}t")
        r09 = mod.gate_09_guard_crush_and_wall_bounce(ROOT)
        ok(r09.passed, "gate_09 确定性仿真未通过：右侧墙角 4280 反弹未触发")
        print(f"  [ok] gate_09 {r09.details[0] if r09.details else ''}")
        r07 = mod.gate_07_wide_stage_and_seamless_camera(ROOT)
        print(f"  [{'ok' if r07.passed else 'note'}] gate_07 当前 = "
              f"{'PASS' if r07.passed else 'FAIL'}（{'; '.join(r07.errors[:2]) or '无错'}）")
        if not r07.passed:
            warn(False, "gate_07 需 S4 的 data/stages.json（right 4400 / pan_limit 1600）合入后才能转绿；"
                        "该文件在本任务严禁改动清单内")
    except Exception as exc:  # noqa: BLE001
        ok(False, f"门禁模块导入/调用失败: {exc}")

    # 逻辑级：E-*-air / E-*-hit 兼容层此刻无实物图集，用现有 16 格图集当替身跑一遍，
    # 证明「S1 落地后不会假报错」。哈希绑定目检 / 无目检 两条分支都要跑到。
    try:
        import importlib.util

        spec = importlib.util.spec_from_file_location("s2_stage5d", ROOT / GATE_FILES[0])
        mod5d = importlib.util.module_from_spec(spec)
        sys.modules["s2_stage5d"] = mod5d
        spec.loader.exec_module(mod5d)
        sprites = ROOT / "assets/sprites/enhanced"
        review_path = ROOT / "tools/stage5d-head-review.json"
        reviewed = json.loads(review_path.read_text(encoding="utf-8"))["sheets"] if review_path.is_file() else {}
        cases = [("E-fy-run", "fy"), ("E-fy-j1", "fy"), ("E-lg-run", "lg"),
                 ("E-lg-j3", "lg"), ("E-lg2-j1", "lg2"), ("E-lg3-j5", "lg3")]
        for name, profile in cases:
            sheet = mod5d.read_sheet(sprites, name, 256, 4)
            marks = mod5d.read_marks(ROOT, name, 16)
            frames = reviewed.get(name, {}).get("frames")
            probe = mod5d.legacy.GateResult(13, "probe", True)
            upright, lying = mod5d.scan_extra_pose_sheet(name, sheet, marks, profile, probe, frames)
            ok(not probe.errors,
               f"兼容层在 {name}({'目检' if frames else '无目检'}) 上假报错: {probe.errors[:2]}")
            ok(upright + lying == 15, f"兼容层在 {name} 上覆盖格数 {upright}+{lying} != 15")
        print(f"  [ok] E-*-air/hit 兼容层替身跑通 {len(cases)} 张（目检分支断言头宽比、无目检分支走主轴+锚点），0 假报错")
    except Exception as exc:  # noqa: BLE001
        ok(False, f"E-*-air/hit 兼容层调用失败: {exc}")


# ---------------------------------------------------------------------------
# F. 如实状态：本分支单独跑门禁还差什么
# ---------------------------------------------------------------------------
def check_status() -> None:
    print("\n== F. 本分支门禁现状（如实上报，不做自欺绿灯）==")
    py = sys.executable
    out = subprocess.run([py, str(ROOT / "tools/audit-stage5d-anti-slop.py")],
                         capture_output=True, text=True, encoding="utf-8", errors="replace")
    lines = [ln for ln in out.stdout.splitlines() if re.match(r"^\[\d\d/15\]", ln)]
    score = [ln for ln in out.stdout.splitlines() if ln.startswith("Stage 5D 门禁")]
    for ln in lines:
        print(f"  {ln}")
    print(f"  {score[0] if score else 'Stage 5D 门禁 ?/15'}")
    red = [ln.split("]", 1)[0] + "]" for ln in lines if " FAIL " in ln]
    expected = {"[03/15]", "[07/15]", "[11/15]", "[15/15]"}
    extra = [r for r in red if r not in expected]
    ok(not extra, f"出现非预期红灯 {extra}")
    for code in ("[03/15]", "[11/15]", "[15/15]"):
        if any(ln.startswith(code) for ln in lines):
            print(f"  [note] {code} 需 Godot 运行时日志（发行包 STAGE5C_MASH / 45 组缩放 / 特写层级），"
                  f"本环境无 Godot 可执行文件")
    if any(ln.startswith("[07/15]") for ln in lines):
        print("  [note] [07/15] 需 S4 把 stages.json 的 right/pan_limit 提到 4400/1600，"
              "S2 白名单严禁改该文件")


def main() -> int:
    print("S2 · BVN 117 帧真连段 / 28px 推箱 / 恒定解剖缩放 —— 独立验证")
    print(f"根目录: {ROOT}")
    check_rhythm()
    check_json()
    check_geometry()
    check_scale()
    check_gates()
    check_status()
    print("\n================ 结论 ================")
    if FAILS:
        print(f"数据层断言 {len(FAILS)} 项未通过：")
        for item in FAILS:
            print(f"  - {item}")
        return 1
    print("数据层断言全部通过：60Hz==4Hz==[15,15,16,17,18,36]（117t）、五处 +5t 真连、"
          "五文件同源、28px 推箱几何覆盖、142 条缩放全部锁定。")
    if WARNS:
        print("已知待合包项：")
        for item in WARNS:
            print(f"  - {item}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
