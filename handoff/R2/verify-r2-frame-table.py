#!/usr/bin/env python3
"""R2 自测：Stage 6R 真连段 BVN 帧表 / 击退硬直配平 / 打击感阶梯 / 门禁同步。

只读校验，不改任何文件。退出码 0 = 全部通过。
用法： python handoff/R2/verify-r2-frame-table.py
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FORMS = ("fy", "fy2", "lg", "lg2", "lg3")
SLOTS = ("砍1", "砍2", "砍3", "砍4", "砍5", "砍6")

# frames, startup, active, recovery, hit_frame, commit, hitstop, hitstun, blockstun,
# step, knockback, special_cancel_tick, cancel_after, cancel_window, hit_cancel_window,
# chain_buffer_window
TABLE = {
    "砍1": dict(frames=30, startup=9,  active=4, recovery=17, hit_frame=10, commit=21, hitstop=5,
                hitstun=26, blockstun=17, step=22.0, knockback=[18, 0],
                cancel_window=[12, 30], hit_cancel_window=[10, 30], chain_buffer_window=[7, 30]),
    "砍2": dict(frames=32, startup=10, active=4, recovery=18, hit_frame=11, commit=23, hitstop=6,
                hitstun=28, blockstun=18, step=26.0, knockback=[22, 0],
                cancel_window=[13, 32], hit_cancel_window=[11, 32], chain_buffer_window=[8, 32]),
    "砍3": dict(frames=34, startup=11, active=4, recovery=19, hit_frame=12, commit=25, hitstop=7,
                hitstun=30, blockstun=19, step=30.0, knockback=[26, 0],
                cancel_window=[14, 34], hit_cancel_window=[12, 34], chain_buffer_window=[9, 34]),
    "砍4": dict(frames=36, startup=12, active=4, recovery=20, hit_frame=13, commit=27, hitstop=8,
                hitstun=32, blockstun=20, step=36.0, knockback=[32, 0],
                cancel_window=[15, 36], hit_cancel_window=[13, 36], chain_buffer_window=[10, 36]),
    "砍5": dict(frames=40, startup=13, active=4, recovery=23, hit_frame=14, commit=30, hitstop=10,
                hitstun=36, blockstun=22, step=44.0, knockback=[40, 0],
                cancel_window=[16, 40], hit_cancel_window=[14, 40], chain_buffer_window=[11, 40]),
    "砍6": dict(frames=48, startup=15, active=5, recovery=28, hit_frame=16, commit=36, hitstop=14,
                hitstun=42, blockstun=24, step=56.0, knockback=[26, -15],
                cancel_window=[18, 48], hit_cancel_window=[16, 48], chain_buffer_window=[13, 48]),
}

HIT_FEEL_J = {
    "J1": {"tier": "light", "freeze": 5,  "shake": 0.0, "shake_ticks": 0,  "flash_ticks": 0,
           "flash_alpha": 0.0, "tint": 3, "target_shake": 5,  "sfx": "S1_light"},
    "J2": {"tier": "light", "freeze": 6,  "shake": 0.0, "shake_ticks": 0,  "flash_ticks": 0,
           "flash_alpha": 0.0, "tint": 4, "target_shake": 5,  "sfx": "S1_light"},
    "J3": {"tier": "mid",   "freeze": 7,  "shake": 0.0, "shake_ticks": 0,  "flash_ticks": 0,
           "flash_alpha": 0.0, "tint": 5, "target_shake": 6,  "sfx": "S2_mid"},
    "J4": {"tier": "mid",   "freeze": 8,  "shake": 1.2, "shake_ticks": 4,  "flash_ticks": 0,
           "flash_alpha": 0.0, "tint": 6, "target_shake": 7,  "sfx": "S2_mid"},
    "J5": {"tier": "mid",   "freeze": 10, "shake": 2.0, "shake_ticks": 6,  "flash_ticks": 0,
           "flash_alpha": 0.0, "tint": 7, "target_shake": 9,  "sfx": "S3_heavy"},
    "J6": {"tier": "heavy", "freeze": 14, "shake": 3.5, "shake_ticks": 10, "flash_ticks": 0,
           "flash_alpha": 0.0, "tint": 9, "target_shake": 11, "sfx": "S3_heavy"},
}

errors = []
notes = []


def fail(message):
    errors.append(message)


def check(node, slot, where, require_hit_type=False):
    """逐字段比对单个槽位对象。"""
    t = TABLE[slot]
    expected = {
        "frames": t["frames"], "startup": t["startup"], "active": t["active"],
        "recovery": t["recovery"], "hit_frames": [t["hit_frame"]],
        "min_chain_commit_tick": t["commit"], "hitstop": t["hitstop"],
        "hitstun": t["hitstun"], "blockstun": t["blockstun"], "step": t["step"],
        "knockback": t["knockback"], "special_cancel_tick": t["hit_frame"] + 2,
        "cancel_after": t["hit_frame"] + 2, "cancel_window": t["cancel_window"],
        "hit_cancel_window": t["hit_cancel_window"],
        "chain_buffer_window": t["chain_buffer_window"],
    }
    for key, want in expected.items():
        got = node.get(key)
        if got != want:
            fail(f"{where}.{key} = {got!r}，预期 {want!r}")
    if require_hit_type:
        if "hit_type" in node:
            fail(f"{where} 仍残留无效蛇形 hit_type={node['hit_type']!r}")
        if node.get("hitType") != 5:
            fail(f"{where}.hitType = {node.get('hitType')!r}，预期驼峰 5")
        if node.get("repeat_lock_ticks") != 56:
            fail(f"{where}.repeat_lock_ticks = {node.get('repeat_lock_ticks')!r}，预期 56")
    # 帧数恒等式与窗口自洽（不依赖表，独立复算一遍）
    if node["startup"] + node["active"] + node["recovery"] != node["frames"]:
        fail(f"{where} startup+active+recovery != frames")
    if node["hit_frames"][0] != node["startup"] + 1:
        fail(f"{where} hit_frame != startup+1")
    if node["chain_buffer_window"] != [node["hit_frames"][0] - 3, node["frames"]]:
        fail(f"{where} chain_buffer_window 偏离 [hit-3, frames]")
    if node["hit_cancel_window"] != [node["hit_frames"][0], node["frames"]]:
        fail(f"{where} hit_cancel_window 偏离 [hit, frames]")
    if node["cancel_window"] != [node["hit_frames"][0] + 2, node["frames"]]:
        fail(f"{where} cancel_window 偏离 [hit+2, frames]")


# ---- 1. 两个业务 JSON 合法解析 ----
patch = json.loads((ROOT / "data/config/frame-balance-patch.json").read_text(encoding="utf-8"))
feel = json.loads((ROOT / "data/config/hit-feel.json").read_text(encoding="utf-8"))
notes.append("frame-balance-patch.json / hit-feel.json 解析零语法错误")

mp = patch["moves_patch"]

# ---- 2. 五形态 砍1..砍6 ----
for form in FORMS:
    for slot in SLOTS:
        check(mp[form][slot], slot, f"moves_patch.{form}.{slot}", require_hit_type=(slot == "砍6"))

# ---- 3. by_id 通道 fy.j6..lg3.j6 必须与砍6 逐值一致 ----
for form in FORMS:
    key = form + ".j6"
    check(mp[key], "砍6", f"moves_patch.{key}", require_hit_type=True)

# ---- 4. new_slots 登记表 ----
slot6 = patch["new_slots"]["砍6"]
if slot6["shared"].get("hit_type") is not None:
    fail("new_slots.砍6.shared 仍残蛇形 hit_type")
for key in ("hit_frames", "hitstop", "knockback", "min_chain_commit_tick",
            "special_cancel_tick", "hitstun", "blockstun", "hitType", "repeat_lock_ticks"):
    want = {"hit_frames": [16], "hitstop": 14, "knockback": [26, -15],
            "min_chain_commit_tick": 36, "special_cancel_tick": 18, "hitstun": 42,
            "blockstun": 24, "hitType": 5, "repeat_lock_ticks": 56}[key]
    if slot6["shared"].get(key) != want:
        fail(f"new_slots.砍6.shared.{key} = {slot6['shared'].get(key)!r}，预期 {want!r}")
for form in FORMS:
    node = slot6["per_profile"][form]
    check(node, "砍6", f"new_slots.砍6.per_profile.{form}")
    if node.get("hitType") != 5:
        fail(f"new_slots.砍6.per_profile.{form}.hitType = {node.get('hitType')!r}，预期 5")

# ---- 5. normal_chain 登记表 ----
nc = patch["normal_chain"]
frames_seq = [TABLE[s]["frames"] for s in SLOTS]
commits_seq = [TABLE[s]["commit"] for s in SLOTS]
if nc.get("beat_grid") != commits_seq:
    fail(f"normal_chain.beat_grid = {nc.get('beat_grid')}，预期 {commits_seq}")
if nc.get("hit_frame_grid") != [TABLE[s]["hit_frame"] for s in SLOTS]:
    fail(f"normal_chain.hit_frame_grid 与帧表不符")
if nc.get("hitstop_grid") != [TABLE[s]["hitstop"] for s in SLOTS]:
    fail(f"normal_chain.hitstop_grid 与帧表不符")
for form, block in nc["per_profile"].items():
    if block["frames"] != frames_seq:
        fail(f"normal_chain.per_profile.{form}.frames = {block['frames']}，预期 {frames_seq}")
    if block["total_frames"] != sum(frames_seq):
        fail(f"normal_chain.per_profile.{form}.total_frames = {block['total_frames']}")
    for beat in block["beats"]:
        t = TABLE[beat["slot"]]
        if (beat["frames"], beat["hit_frame"], beat["hitstop"], beat["min_chain_commit_tick"],
                beat["special_cancel_tick"], beat["buffer_window"]) != (
                t["frames"], t["hit_frame"], t["hitstop"], t["commit"], t["hit_frame"] + 2,
                t["chain_buffer_window"]):
            fail(f"normal_chain.per_profile.{form}.beats[{beat['slot']}] 与帧表不符")

# ---- 6. 真连段余量：hitstun[k] - ΔT_k == 4 ----
deltas = []
for k in range(5):
    a, b = TABLE[SLOTS[k]], TABLE[SLOTS[k + 1]]
    dt = (a["commit"] - a["hit_frame"]) + b["hit_frame"]
    deltas.append(dt)
    margin = a["hitstun"] - dt
    if margin != 4:
        fail(f"{SLOTS[k]}→{SLOTS[k + 1]} 真连段余量 = {margin}t，预期 +4t（ΔT={dt}t, hitstun={a['hitstun']}）")
notes.append("ΔT = " + str(deltas) + "，hitstun = " + str([TABLE[s]["hitstun"] for s in SLOTS[:-1]])
             + "，逐段余量恰为 +4t（k=0..4）")

# ---- 6b. 复刻运行时合并顺序，证明 by_id 通道不会把砍6 打回旧值 ----
def merge_fields(target, patch_dict):
    for field, value in patch_dict.items():
        if isinstance(target.get(field), dict) and isinstance(value, dict):
            merge_fields(target[field], value)
        else:
            target[field] = value


for form in FORMS:
    # arena.gd:332-333 先以 砍5 复制注册 砍6
    runtime = dict(mp[form]["砍5"])
    runtime.update({"slot": "砍6", "move_id": form + ".j6", "name": "连斩·终式", "reach": 170.0})
    # merge_balance: by_profile 通道
    merge_fields(runtime, mp[form]["砍6"])
    # merge_balance: by_id 通道（后执行，最易把前值覆盖回旧表）
    merge_fields(runtime, mp.get(runtime.get("move_id", ""), {}))
    check(runtime, "砍6", f"runtime[{form}.j6]（by_profile→by_id 合并后）", require_hit_type=True)

# ---- 7. 常量与既有不变量 ----
cc = patch["combat_constants"]
if cc.get("min_chain_commit_offset_hit") != 11:
    fail(f"combat_constants.min_chain_commit_offset_hit = {cc.get('min_chain_commit_offset_hit')}")
if cc.get("min_chain_commit_offset_whiff") != 16:
    fail(f"combat_constants.min_chain_commit_offset_whiff = {cc.get('min_chain_commit_offset_whiff')}")
for key, want in (("camera_zoom_min", 0.68), ("camera_zoom_max", 0.78), ("camera_zoom_super", 0.90),
                  ("ground_velocity_world", 24.0), ("ground_back_velocity_world", 24.0),
                  ("dash", 480), ("ghost_step", 500), ("lg_berserk_ticks", 480)):
    if cc.get(key) != want:
        fail(f"combat_constants.{key} = {cc.get(key)!r}，既有不变量预期 {want!r}")
if patch["profiles_patch"]["fy2"]["transform_rule"] != {"revive_hp": 0.5, "damage_multiplier": 1.3,
                                                        "damage_taken_multiplier": 1.25}:
    fail("profiles_patch.fy2.transform_rule 被改动")
if patch["profiles_patch"]["lg3"]["transform_rule"] != {"damage_multiplier": 1.28,
                                                        "damage_taken_multiplier": 0.7}:
    fail("profiles_patch.lg3.transform_rule 被改动")

# ---- 8. hit-feel slot_map J1..J6 与 limits ----
for key, want in HIT_FEEL_J.items():
    got = feel["slot_map"].get(key)
    if got != want:
        fail(f"hit-feel.slot_map.{key} = {got!r}，预期 {want!r}")
for key, want in (("target_shake_max", 12), ("freeze_max", 14)):
    if feel["limits"].get(key) != want:
        fail(f"hit-feel.limits.{key} = {feel['limits'].get(key)!r}，预期 {want!r}")
untouched = {"CLASH": "clash", "SJ": {"tier": "mid", "freeze": 5, "shake": 1.5, "shake_ticks": 4},
             "SI": "super", "I": "heavy", "KJ": "light", "KI": "heavy"}
for key, want in untouched.items():
    if feel["slot_map"].get(key) != want:
        fail(f"hit-feel.slot_map.{key} 被意外改动：{feel['slot_map'].get(key)!r}")
if len(feel["multihit"]) != 4:
    fail(f"hit-feel.multihit 条目数 = {len(feel['multihit'])}，预期 4（三气归来/万我大手印/气盖山河/龙门镇岳）")
if feel["move_overrides"]["lg.i"].get("freeze") != 12:
    fail("hit-feel.move_overrides.lg.i 被意外改动")

# ---- 9. 门禁常量同步 ----
gate_src = (ROOT / "tools/audit-stage5d-anti-slop.py").read_text(encoding="utf-8")
body = gate_src.split("def gate_03_stage6_rhythm", 1)[1].split("\ndef ", 1)[0]
frames_m = re.search(r"^\s*frames = \(([\d,\s]+)\)", body, re.M)
commits_m = re.search(r"^\s*commits = \(([\d,\s]+)\)", body, re.M)
if not (frames_m and commits_m):
    fail("audit-stage5d-anti-slop.py::gate_03_stage6_rhythm 未找到 frames / commits 常量")
else:
    gate_frames = [int(v) for v in frames_m.group(1).split(",")]
    gate_commits = [int(v) for v in commits_m.group(1).split(",")]
    if gate_frames != frames_seq:
        fail(f"gate_03.frames = {gate_frames}，预期 {frames_seq}")
    if gate_commits != commits_seq:
        fail(f"gate_03.commits = {gate_commits}，预期 {commits_seq}")
    expected = gate_commits[:-1] + [gate_frames[-1]]
    if expected != [21, 23, 25, 27, 30, 48]:
        fail(f"gate_03.expected = {expected}，预期 [21,23,25,27,30,48]")
    notes.append(f"gate_03 expected = {expected} 合计 {sum(expected)}t（清单要求里的 187t 系笔误："
                 f"21+23+25+27+30+48 = {sum(expected)}t），与 R3 ComboRhythmController 的分段 commit 序列同源")

# ---- 输出 ----
print("== R2 Stage 6R 帧表自测 ==")
for line in notes:
    print("  +", line)
print(f"  受检槽位：{len(FORMS) * len(SLOTS)} 条 moves_patch + {len(FORMS)} 条 by_id + "
      f"{len(FORMS)} 条 new_slots + {len(FORMS)} 组 normal_chain + {len(HIT_FEEL_J)} 条 hit-feel")
if errors:
    print(f"\n失败 {len(errors)} 项：")
    for message in errors:
        print("  !", message)
    sys.exit(1)
print("\n全部校验通过。")
sys.exit(0)
