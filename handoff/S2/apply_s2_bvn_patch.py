#!/usr/bin/env python3
"""S2 数据层一次性改写脚本（幂等）：BVN 117 帧真连段 / 28px 推箱 / 恒定解剖缩放。

写入范围严格限定在任务书白名单的 6 个 JSON：
  data/config/frame-balance-patch.json
  data/config/stage5c-combat.json
  data/config/guzhenren-vfx-timeline.json
  data/config/hit-feel.json
  data/config/fighter-scale.json
  data/v5-combat.json

跑法：python handoff/S2/apply_s2_bvn_patch.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FORMS = ("fy", "fy2", "lg", "lg2", "lg3")
SLOTS = ("砍1", "砍2", "砍3", "砍4", "砍5", "砍6")

# ---------------------------------------------------------------------------
# 唯一真值表（任务书第二章第 1 节）：
#   frames / startup / active / recovery / hit / commit / step / hitstun / blockstun / knockback / hitType / hitstop
# 约定：frames = startup + active + recovery（本仓库既有口径，R2 同源）；
#       命中 tick == startup（碰撞体在起手最后一拍张开），commit 为切段消费 tick。
# ---------------------------------------------------------------------------
SPEC = {
    "砍1": dict(frames=22, startup=6, active=4, recovery=12, hit=6, commit=15, step=16.0,
                hitstun=20, blockstun=11, knockback=[7, 0], hitType=1, hitstop=3),
    "砍2": dict(frames=23, startup=6, active=4, recovery=13, hit=6, commit=15, step=18.0,
                hitstun=21, blockstun=11, knockback=[8, 0], hitType=1, hitstop=3),
    "砍3": dict(frames=24, startup=7, active=4, recovery=13, hit=7, commit=16, step=20.0,
                hitstun=22, blockstun=12, knockback=[10, 0], hitType=2, hitstop=4),
    "砍4": dict(frames=26, startup=8, active=4, recovery=14, hit=8, commit=17, step=22.0,
                hitstun=23, blockstun=13, knockback=[12, 0], hitType=2, hitstop=4),
    "砍5": dict(frames=28, startup=9, active=4, recovery=15, hit=9, commit=18, step=26.0,
                hitstun=26, blockstun=15, knockback=[15, 0], hitType=3, hitstop=6),
    "砍6": dict(frames=36, startup=12, active=5, recovery=19, hit=12, commit=26, step=36.0,
                hitstun=38, blockstun=18, knockback=[28, -15.5], hitType=4, hitstop=10),
}
FRAMES = [SPEC[s]["frames"] for s in SLOTS]          # 22 23 24 26 28 36
HITS = [SPEC[s]["hit"] for s in SLOTS]               # 6 6 7 8 9 12
COMMITS = [SPEC[s]["commit"] for s in SLOTS]         # 15 15 16 17 18 26
STEPS = [SPEC[s]["step"] for s in SLOTS]
HITSTUN = [SPEC[s]["hitstun"] for s in SLOTS]
BLOCKSTUN = [SPEC[s]["blockstun"] for s in SLOTS]
HITSTOP = [SPEC[s]["hitstop"] for s in SLOTS]        # 3 3 4 4 6 10
HIT_TYPES = [SPEC[s]["hitType"] for s in SLOTS]
LEAD, FLOOR = 5, 1          # S3 ComboRhythmController.BUFFER_LEAD / BUFFER_FLOOR

PUSHBOX_HALF = 28           # 贴身中心距 56 world px（人物躯干肩宽）
HURTBOX_HALF = [32, 36]     # 受击盒半宽区间（S3 torso_box 目标值）
TIP_WORLD = [86, 88, 90, 93, 96, 98]   # 砍1..砍6 前伸尖端


def load(rel: str):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def dump(rel: str, data) -> None:
    # 仓库统一 LF（core.autocrlf=input）：显式 newline="\n"，避免 Windows 文本模式写出 CRLF 造成整文件噪音 diff。
    (ROOT / rel).write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n"
    )


def note_for(slot: str, spec: dict) -> str:
    idx = SLOTS.index(slot)
    return (f"第 {idx + 1} 拍 · BVN 117t 真连段：{spec['frames']}t / 起手 {spec['startup']}t / "
            f"命中 {spec['hit']}t / 顿帧 {spec['hitstop']}t / 节拍 {spec['commit']}t / "
            f"前踏 {spec['step']:g}px / 硬直 {spec['hitstun']} / 格挡 {spec['blockstun']} / "
            f"击退 {spec['knockback']} / hitType {spec['hitType']} / repeat_lock {spec['frames'] + 8}t")


def slot_fields(spec: dict) -> dict:
    """所有随帧长联动的派生字段，一次算全，避免账实不符。"""
    hit, frames = spec["hit"], spec["frames"]
    return {
        "frames": frames,
        "startup": spec["startup"],
        "active": spec["active"],
        "recovery": spec["recovery"],
        "hit_frames": [hit],
        "hitstop": spec["hitstop"],
        "hitstun": spec["hitstun"],
        "blockstun": spec["blockstun"],
        "step": spec["step"],
        "knockback": spec["knockback"],
        "hitType": spec["hitType"],
        "min_chain_commit_tick": spec["commit"],
        "cancel_window": [hit + 2, frames],
        "hit_cancel_window": [hit, frames],
        "cancel_after": hit + 2,
        "special_cancel_tick": hit + 2,
        "chain_buffer_window": [max(FLOOR, hit - LEAD), frames],
        "repeat_lock_ticks": frames + 8,
    }


# ---------------------------------------------------------------------------
# 1) frame-balance-patch.json
# ---------------------------------------------------------------------------
def patch_frame_balance() -> None:
    rel = "data/config/frame-balance-patch.json"
    d = load(rel)
    mp = d["moves_patch"]

    for form in FORMS:
        for slot in SLOTS:
            spec = SPEC[slot]
            entry = mp[form][slot]
            fields = slot_fields(spec)
            fields["note"] = note_for(slot, spec)
            entry.update(fields)

        # by_id 通道（arena.gd 注册砍6 时 move_id = id + ".j6"，by_id 在 by_profile 之后合流，必须同源）
        j6 = mp.get(f"{form}.j6")
        if isinstance(j6, dict):
            fields = slot_fields(SPEC["砍6"])
            fields["note"] = ("六段普攻终结段 · BVN 117t：36t / 起手 12t / 命中 12t / 顿帧 10t / "
                              "节拍 26t / 前踏 36px / 击退 [28,-15.5] / hitType 4 / repeat_lock 44t"
                              "（与 moves_patch 砍6 同源，by_id 通道亦为真值）")
            j6.update(fields)

    # new_slots.砍6.per_profile
    per = d["new_slots"]["砍6"]["per_profile"]
    for form in FORMS:
        fields = slot_fields(SPEC["砍6"])
        fields["note"] = ("终结重击 · BVN 117t：36t / 起手 12t / 命中 12t / 顿帧 10t / 节拍 26t / "
                          "前踏 36px / 硬直 38 / 格挡 18 / 击退 [28,-15.5] / hitType 4 / repeat_lock 44t")
        per[form] = fields if not isinstance(per.get(form), dict) else {**per[form], **fields}

    # normal_chain 登记表
    nc = d["normal_chain"]
    nc["description"] = ("六段普攻节拍网格：全形态统一 BVN 117t 真连段单拍（commits 15/15/16/17/18/26，"
                         "每段留 +5t 受击硬直余量），段长 22/23/24/26/28/36t 递进；"
                         "total_frames 为六段动画帧长之和 159t，combo_ticks 为真连段实际消费 117t（= 1.95s）")
    nc["tick_hz"] = 60
    nc["hit_frame_grid"] = list(HITS)
    nc["hitstop_grid"] = list(HITSTOP)
    nc["input_buffer_ticks"] = LEAD
    nc["min_commit_offset_hit"] = COMMITS[0] - HITS[0]                  # 9 = hit + 9
    nc["min_commit_offset_whiff"] = (COMMITS[0] - HITS[0]) + 4          # whiff = commit + WHIFF_DELAY(4)
    nc["chain_reset_ticks"] = 12
    nc["beat_grid"] = list(COMMITS)

    for form in FORMS:
        block = nc["per_profile"][form]
        block["frames"] = list(FRAMES)
        # total_frames = 六段动画帧长之和（159t，与段内 recovery 口径一致）；
        # combo_ticks = 真连段实际消费到的时长（commit 累计 + 末段全长 = 117t）——两者不同义，不可混用。
        block["total_frames"] = sum(FRAMES)
        block["total_seconds"] = round(sum(FRAMES) / 60.0, 3)
        block["combo_ticks"] = sum(COMMITS[:-1]) + FRAMES[-1]
        block["combo_seconds"] = round(block["combo_ticks"] / 60.0, 3)
        beats = []
        for idx, slot in enumerate(SLOTS):
            spec = SPEC[slot]
            hit = spec["hit"]
            beats.append({
                "slot": slot,
                "frames": spec["frames"],
                "hit_frame": hit,
                "hitstop": spec["hitstop"],
                "min_chain_commit_tick": spec["commit"],
                "special_cancel_tick": hit + 2,
                "buffer_window": [max(FLOOR, hit - LEAD), spec["frames"]],
                "queued_normal_slot": SLOTS[idx + 1] if idx < len(SLOTS) - 1 else "",
            })
        block["beats"] = beats

    hl = d["stage5c_highlights"]["normal_chain"]
    hl["segments"] = [5, 6]
    hl["frames_per_segment"] = [list(FRAMES[:5]), [FRAMES[5]]]
    hl["buffer_ticks"] = [max(FLOOR, HITS[0] - LEAD), max(FLOOR, HITS[5] - LEAD)]
    hl["per_profile_total_frames"] = {form: sum(FRAMES) for form in FORMS}

    # 推箱 / 命中覆盖契约块（供 S3 战斗接触层与 S4 相机共用同一把尺子）
    d["pushbox_and_hitbox"] = {
        "description": ("贴身肉搏推箱与有效打击框契约。推箱半宽 28 → 双方中心距 56 world px；"
                        "命中判定另由 arena.resolve_strike 的接触闸门 gating（砍1 ≤ 84px、后续段 ≤ 72px），"
                        "故 56px 贴身与 96px 起手都在闸门内。"),
        "pushbox_half_width": PUSHBOX_HALF,
        "pushbox_height": 125,
        "center_distance_world": PUSHBOX_HALF * 2,
        "hurtbox_half_width": HURTBOX_HALF,
        "normal_front_world": 6,
        "normal_tip_world": dict(zip(SLOTS, TIP_WORLD)),
        "contact_gate_world": {"砍1": 84, "砍2..砍6": 72},
        "reach_rule": ("arena.normal_reach_box = Rect2(x + 10, reach - 10)：判定框覆盖 [x+10, x+reach]；"
                       "x+10 已落在 56px 贴身时对方受击盒 [29, 83] 内侧，等效内缘覆盖 6~10wpx"),
        "verified_at": "handoff/S2/rhythm_proof.txt",
    }

    # 审计追加（既有 71 条一条不改，只追加本轮声明）
    d["audit_notes"].extend([
        "S2（s7）：moves_patch 五形态 × 砍1..砍6 与 by_id .j6 通道、new_slots.砍6 全部重写为 BVN 117t 真连段表"
        "（frames 22/23/24/26/28/36，commits 15/15/16/17/18/26，hitstun 20/21/22/23/26/38，"
        "hitstop 3/3/4/4/6/10，knockback 7/8/10/12/15/[28,-15.5]，hitType 1/1/2/2/3/4）。",
        "S2：砍6 的 min_chain_commit_tick=26 与 S3 ComboRhythmController.NORMAL_BEATS[5] 相等，"
        "arena.apply_stage5c_rules 的 `commit != beat` 兜底分支不再触发，数据层数值（含 hitstop 3/3/4/4/6/10）"
        "才是实机真值；若 S3 把 NORMAL_BEATS 改回旧值，该分支会用 [5,6,7,8,10,14] 反覆盖，属回归红线。",
        "S2：repeat_lock_ticks 统一取 frames + 8（30/31/32/34/36/44），special_cancel_tick 与 cancel_after "
        "取 hit + 2（8/8/9/10/11/14），chain_buffer_window 取 [max(1, hit-5), frames] 对齐 S3 BUFFER_LEAD=5 / BUFFER_FLOOR=1。",
        "S2：pushbox_half_width 由 44 降为 28（中心距 56 world px）。旧值 44 使最小中心距 88 > 砍1 接触闸门 84，"
        "砍1 贴身必挥空 → 整条链从第一拍就断，这是「普攻打不到人」的帧级根因。",
        "S2：stage5c-combat.movement.normal_ranges 由 116..170 收紧为 86/88/90/93/96/98，"
        "对应任务书「贴身内侧 → 前伸尖端 86~98 world px」的打击覆盖带。",
    ])

    dump(rel, d)
    print(f"[ok] {rel}")


# ---------------------------------------------------------------------------
# 2) stage5c-combat.json / v5-combat.json
# ---------------------------------------------------------------------------
def patch_combat_configs() -> None:
    rel = "data/config/stage5c-combat.json"
    d = load(rel)
    d["movement"]["normal_ranges"] = list(TIP_WORLD)
    dump(rel, d)
    print(f"[ok] {rel} normal_ranges -> {TIP_WORLD}")

    rel = "data/v5-combat.json"
    d = load(rel)
    d["pushbox_half_width"] = PUSHBOX_HALF
    d["normal_ranges"] = list(TIP_WORLD[:5])
    dump(rel, d)
    print(f"[ok] {rel} pushbox_half_width -> {PUSHBOX_HALF}, normal_ranges -> {TIP_WORLD[:5]}")


# ---------------------------------------------------------------------------
# 3) hit-feel.json —— 普攻 6 段脆爽顿帧
# ---------------------------------------------------------------------------
def patch_hit_feel() -> None:
    """hit-feel.json 是手工对齐排版的紧凑风格（档位一行一条），整文件 json.dump 会重排成
    「一行一个键」，把 6 个数字的改动埋进 500 行噪音里。这里只做行内定点替换，保留原版式。"""
    rel = "data/config/hit-feel.json"
    path = ROOT / rel
    text = path.read_text(encoding="utf-8")

    for idx, freeze in enumerate(HITSTOP):
        key = idx + 1
        pattern = re.compile(rf'("J{key}":\s*\{{[^\n]*?"freeze":\s*)(-?\d+)')
        text, hits = pattern.subn(lambda m: f"{m.group(1)}{freeze}", text, count=1)
        if hits != 1:
            raise SystemExit(f"hit-feel.json 中 J{key} 的 freeze 未命中")

    new_comment = (
        '  "stage5c": "Stage5C 非对称顿帧：light 4 · mid 6 · heavy 8 · launch 10 · super 14 · clash 10'
        "（受击方 = 共享顿帧 freeze）；attacker_offset = 攻击方提前解冻帧数"
        "（compute_hit_response 返回 attacker_freeze_ticks / defender_freeze_ticks）。"
        "普攻 6 段 freeze（= 帧表 hitstop / hit_freeze_ticks 同源）3/3/4/4/6/10："
        "砍1..砍4 = 50~66ms 利落微顿（碰肉卡肉但不拖连段），砍5 = 6t 重拍蓄势，砍6 = 10t 浮空终结爆点。"
        "directional_jitter：受击方沿击退向量先推后回弹、按顿帧线性衰减（hit_shake_offset）。"
        "flash_uniforms：bvn_fighter_aura.flash_amount 阶梯衰减曲线（peak / hold_ticks / steps / color）。"
        'J6 = 砍6 终结段；CLASH / 拼刀 = 拼刀档。",'
    )
    text, hits = re.subn(r'^  "stage5c": ".*",$', new_comment, text, flags=re.M, count=1)
    if hits != 1:
        raise SystemExit("hit-feel.json 的 stage5c 说明行未命中")

    data = json.loads(text)          # 先验证再落盘，避免写出半坏文件
    for idx, freeze in enumerate(HITSTOP):
        if data["slot_map"][f"J{idx + 1}"]["freeze"] != freeze:
            raise SystemExit(f"hit-feel.json 内存校验失败：J{idx + 1}")
    path.write_text(text, encoding="utf-8", newline="\n")
    print(f"[ok] {rel} J1..J6 freeze -> {HITSTOP}（保留原紧凑排版）")


# ---------------------------------------------------------------------------
# 4) guzhenren-vfx-timeline.json —— 设计真值表与帧表同源
# ---------------------------------------------------------------------------
def patch_vfx_timeline() -> None:
    rel = "data/config/guzhenren-vfx-timeline.json"
    d = load(rel)
    for form in FORMS:
        slots = d["profiles"][form]["slots"]
        for idx, slot in enumerate(SLOTS):
            spec = SPEC[slot]
            e = slots[slot]
            e["frames"] = spec["frames"]
            e["startup"] = spec["startup"]
            e["active"] = spec["active"]
            e["recovery"] = spec["recovery"]
            e["hit_frames"] = [spec["hit"]]
            e["hitstop"] = spec["hitstop"]
            e["recovery_effective_ticks"] = spec["recovery"]
            e["impact_tick"] = spec["hit"]
            if isinstance(e.get("vfx_start_tick"), int) and e["vfx_start_tick"] > spec["hit"] - 1:
                e["vfx_start_tick"] = max(0, spec["hit"] - 1)
            if isinstance(e.get("vfx_end_tick"), int) and e["vfx_end_tick"] > spec["frames"] - 1:
                e["vfx_end_tick"] = spec["frames"] - 1
            e["frame_identity_delta"] = e["frames"] - (int(e["startup"]) + int(e["active"]) + int(e["recovery"]))
            e["frame_identity_ok"] = e["frame_identity_delta"] == 0
            e["body_atlas"] = f"stage5c/E-{form}-j{idx + 1}"
            e["note"] = (f"BVN 117t 真连段第 {idx + 1} 拍：{spec['frames']}t / 起手 {spec['startup']}t / "
                         f"命中 {spec['hit']}t / 顿帧 {spec['hitstop']}t / 节拍 {spec['commit']}t；"
                         f"VFX cell 对齐命中 tick {spec['hit']}")

    audit = d["stage5c_audit"]
    audit["frame_sync_with_patch"] = {
        "normals": ("5 形态 × 6 段，frames/startup/active/recovery/hit_frames/hitstop 与 "
                    "frame-balance-patch 同源（22/23/24/26/28/36 · 命中 6/6/7/8/9/12 · 顿帧 3/3/4/4/6/10）"),
        "qu_u": "startup 18 / frames 36 / bolt_speed 20.0",
        "finishers": "7 杀招 runtime 帧数据与 patch 完全一致",
    }
    notes = audit["notes"]
    body = ("砍1..砍6 的 body_atlas 由 stage3c/C-{form}-j1..j5 占位对齐到 stage5c/E-{form}-j1..j6"
            "（stage5c-atlases.json 已注册 E-{form}-j1..j6，砍6 原先写 enhanced/ 前缀，本轮统一为 stage5c/）。")
    if body not in notes:
        notes.append(body)

    dump(rel, d)
    print(f"[ok] {rel} 30 条 slots 帧表与体态图集已同源")


# ---------------------------------------------------------------------------
# 5) fighter-scale.json —— 恒定解剖缩放
# ---------------------------------------------------------------------------
WORLD = {"fy": 120.0, "fy2": 120.0, "lg": 122.0, "lg2": 122.0, "lg3": 122.0}
# 旧 128×128 格直立头身真实像素高度（fy 系 88px / lg 系 89px）→ 落在 1.34~1.38 带内
UPRIGHT_PX = {"fy": 88, "fy2": 88, "lg": 89, "lg2": 89, "lg3": 89}
FORCE_CANON = {
    "stage3b/lg-directionals", "stage3b/lg-hammer", "stage3b/fy-directionals",
    "stage3b/fy-branches", "stage3b/hit-reactions",
}


def canon_scale(profile: str) -> float:
    return round(WORLD[profile] / UPRIGHT_PX[profile], 9)


def patch_fighter_scale() -> None:
    rel = "data/config/fighter-scale.json"
    d = load(rel)
    d["revision"] = 5
    changed = []
    for form in FORMS:
        p = d["profiles"][form]
        p["run_stride_world"] = 384.0
        target = canon_scale(form)
        for key, entry in p["atlases"].items():
            scale = float(entry["atlas_scale"])
            force = key in FORCE_CANON or key.startswith("stage3c/") or not (1.20 <= scale <= 1.45)
            if not force:
                continue
            entry["atlas_scale"] = target
            entry["height_with_hair_horns"] = UPRIGHT_PX[form]
            changed.append((form, key, scale, target))
    dump(rel, d)
    print(f"[ok] {rel} run_stride_world -> 384.0；重锁 {len(changed)} 条图集缩放")
    for form, key, old, new in changed:
        print(f"     {form:4s} {key:32s} {old:.6f} -> {new:.6f}")


def main() -> None:
    patch_frame_balance()
    patch_combat_configs()
    patch_hit_feel()
    patch_vfx_timeline()
    patch_fighter_scale()
    print("\n全部改写完成。")


if __name__ == "__main__":
    main()
