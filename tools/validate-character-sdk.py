#!/usr/bin/env python3
"""
《宿命决战·王庭之战（fate-v5）》Character SDK 零依赖合规校验工具

读取并交叉校验：
  1. data/config/combat-profiles.json
  2. data/moves.json
  3. data/config/fighter-scale.json
  4. data/config/stage4b-assets.json
（若仓库存在 data/config/stage4b-animation.json、data/config/packs.json 或已安装图集清单，也会同步做引用一致性检查）

用法示例：
  python tools/validate-character-sdk.py
  python tools/validate-character-sdk.py --root . --profile fy2
  python tools/validate-character-sdk.py --assets-dir ./external_e_sheets --require-png
"""

from __future__ import annotations

import argparse
import json
import math
import re
import struct
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Set, Tuple

PROFILE_ID_RE = re.compile(r"^[a-z][a-z0-9_]*$")
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"

REQUIRED_SLOTS: Tuple[str, ...] = (
    "砍1",
    "砍2",
    "砍3",
    "砍4",
    "砍5",
    "背身",
    "砍技2",
    "砍技1",
    "招1",
    "招2",
    "招3",
    "必杀",
    "上必杀",
    "超必杀",
    "跳砍",
    "跳招",
    "空中必杀",
    "摔1",
    "派生3",
    "派生4",
)

NORMAL_SLOTS: Tuple[str, ...] = ("砍1", "砍2", "砍3", "砍4", "砍5")

REQUIRED_BASELINE_LANDMARKS: Tuple[str, ...] = (
    "foot",
    "brow",
    "chin",
    "shoulder_back",
    "shoulder_front",
    "hip",
    "palm",
)

REQUIRED_ACTOR_ANCHORS: Tuple[str, ...] = (
    "foot",
    "brow",
    "chin",
    "shoulder_front",
    "shoulder_back",
    "hip",
    "palm",
    "temple_left",
    "temple_right",
)

REQUIRED_FX_ANCHORS: Tuple[str, ...] = (
    "origin",
    "direction",
    "target",
    "ground",
)

EXPECTED_STAGE4B_SHEETS: Tuple[Tuple[str, str, Tuple[int, int]], ...] = (
    ("idle", "idle", (4, 2)),
    ("j1", "strike", (5, 2)),
    ("link12", "link", (4, 2)),
    ("j2", "strike", (5, 2)),
    ("link23", "link", (4, 2)),
    ("j3", "strike", (5, 2)),
    ("link34", "link", (4, 2)),
    ("j4", "strike", (5, 2)),
    ("link45", "link", (4, 2)),
    ("j5", "strike", (5, 2)),
)

BUILTIN_SWF_PROFILES: Set[str] = {"fy", "lg"}


class ValidationReport:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.warnings: List[str] = []

    def error(self, source: str, subject: str, message: str) -> None:
        self.errors.append(f"[ERROR] {source} | {subject}: {message}")

    def warn(self, source: str, subject: str, message: str) -> None:
        self.warnings.append(f"[WARN]  {source} | {subject}: {message}")

    @property
    def ok(self) -> bool:
        return len(self.errors) == 0


def _is_num(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(float(value))


def _is_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _is_point2d(value: Any, max_bound: float = 512.0) -> bool:
    if not isinstance(value, list) or len(value) != 2:
        return False
    return (
        _is_num(value[0])
        and _is_num(value[1])
        and 0.0 <= float(value[0]) <= max_bound
        and 0.0 <= float(value[1]) <= max_bound
    )


def _load_json(path: Path, label: str, report: ValidationReport, required: bool = True) -> Any:
    if not path.is_file():
        if required:
            report.error(label, "file", f"缺失必需配置文件: {path}")
        return None
    try:
        raw = path.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            report.warn(label, "encoding", "文件包含 UTF-8 BOM，建议保存为无 BOM UTF-8")
            text = raw.decode("utf-8-sig")
        else:
            text = raw.decode("utf-8")
        return json.loads(text)
    except UnicodeDecodeError as exc:
        report.error(label, "encoding", f"UTF-8 解码失败: {exc}")
    except json.JSONDecodeError as exc:
        report.error(label, "json", f"JSON 语法解析失败 (line {exc.lineno}, col {exc.colno}): {exc.msg}")
    return None


def _inspect_png_header(path: Path) -> Tuple[bool, str, int, int, int, int]:
    """零依赖读取 PNG IHDR 头，返回 (ok, err, width, height, bit_depth, color_type)。"""
    try:
        with path.open("rb") as fh:
            head = fh.read(29)
    except OSError as exc:
        return False, f"无法读取文件 ({exc})", 0, 0, 0, 0

    if len(head) < 29 or head[:8] != PNG_SIGNATURE:
        return False, "不是合法的 PNG 文件头签名", 0, 0, 0, 0

    chunk_len, chunk_type = struct.unpack(">I4s", head[8:16])
    if chunk_type != b"IHDR" or chunk_len < 13:
        return False, "PNG 首块不是有效的 IHDR", 0, 0, 0, 0

    width, height, bit_depth, color_type, _comp, _filt, _interlace = struct.unpack(">IIBBBBB", head[16:29])
    return True, "", int(width), int(height), int(bit_depth), int(color_type)


def _resolve_hero_index(
    profile_id: str,
    profile_spec: Dict[str, Any],
    heroes: List[Any],
    pack_fighters: Optional[List[str]],
) -> Optional[int]:
    if "hero" in profile_spec:
        val = profile_spec["hero"]
        return int(val) if _is_int(val) else None
    if "hero_index" in profile_spec:
        val = profile_spec["hero_index"]
        return int(val) if _is_int(val) else None

    base_id = re.sub(r"\d+$", "", profile_id)
    if pack_fighters:
        if profile_id in pack_fighters:
            return pack_fighters.index(profile_id)
        if base_id in pack_fighters:
            return pack_fighters.index(base_id)

    if profile_id.startswith("fy"):
        return 0
    if profile_id.startswith("lg"):
        return 1

    # 外部单角色若已在 moves.json["heroes"] 中携带 id/profile_id 标识，也支持自动匹配
    for idx, entry in enumerate(heroes):
        if isinstance(entry, dict) and entry.get("_hero_id") in (profile_id, base_id):
            return idx
    return None


def _validate_moves_json(
    moves_data: Any,
    used_hero_indices: Set[int],
    root: Path,
    require_png: bool,
    report: ValidationReport,
) -> List[Dict[str, Any]]:
    src = "data/moves.json"
    if not isinstance(moves_data, dict):
        report.error(src, "root", "顶层结构必须为 JSON Object")
        return []

    heroes = moves_data.get("heroes")
    if not isinstance(heroes, list) or len(heroes) == 0:
        report.error(src, "heroes", "`heroes` 必须为非空数组")
        return []

    art_dir = root / "art"
    valid_heroes: List[Dict[str, Any]] = []
    for idx, hero_group in enumerate(heroes):
        subj = f"heroes[{idx}]"
        if not isinstance(hero_group, dict):
            report.error(src, subj, "角色招式组必须为 JSON Object")
            valid_heroes.append({})
            continue
        valid_heroes.append(hero_group)

        if idx not in used_hero_indices:
            continue

        for slot in REQUIRED_SLOTS:
            if slot not in hero_group:
                report.error(src, f"{subj}.{slot}", f"缺失标准基础招式槽位 `{slot}`")
                continue
            move = hero_group[slot]
            if not isinstance(move, dict):
                report.error(src, f"{subj}.{slot}", "招式定义必须为 JSON Object")
                continue

            if move.get("slot") != slot:
                report.error(src, f"{subj}.{slot}.slot", f"`slot` 字段值 ({move.get('slot')!r}) 必须等于键名 `{slot}`")
            if not isinstance(move.get("name"), str) or not move["name"].strip():
                report.error(src, f"{subj}.{slot}.name", "`name` 必须为非空字符串")
            if not _is_num(move.get("damage")) or float(move["damage"]) < 0.0:
                report.error(src, f"{subj}.{slot}.damage", "`damage` 必须为 >= 0 的数值")
            if not _is_num(move.get("qi")) or not (0.0 <= float(move["qi"]) <= 300.0):
                report.error(src, f"{subj}.{slot}.qi", "`qi` 必须位于 [0, 300] 区间")
            if not _is_int(move.get("frames")) or int(move["frames"]) < 0:
                report.error(src, f"{subj}.{slot}.frames", "`frames` 必须为 >= 0 的整数")
            if not isinstance(move.get("hit_frames"), list):
                report.error(src, f"{subj}.{slot}.hit_frames", "`hit_frames` 必须为整数数组")
            if not isinstance(move.get("cancel_window"), list):
                report.error(src, f"{subj}.{slot}.cancel_window", "`cancel_window` 必须为数组")

            art_frames = move.get("art_frames", [])
            if not isinstance(art_frames, list):
                report.error(src, f"{subj}.{slot}.art_frames", "`art_frames` 必须为字符串数组")
            else:
                for af in art_frames:
                    if not isinstance(af, str) or not af.strip() or ".." in af or not af.lower().endswith(".png"):
                        report.error(src, f"{subj}.{slot}.art_frames", f"非法资产帧文件名引用: {af!r}")
                    elif require_png and art_dir.is_dir() and not (art_dir / af).is_file():
                        report.error(src, f"{subj}.{slot}.art_frames", f"未找到引用的旧版贴图资产: art/{af}")

    return valid_heroes


def _validate_combat_profiles(
    profiles_data: Any,
    moves_data: Any,
    pack_fighters: Optional[List[str]],
    target_profiles: Set[str],
    root: Path,
    require_png: bool,
    report: ValidationReport,
) -> Dict[str, int]:
    src = "data/config/combat-profiles.json"
    hero_map: Dict[str, int] = {}
    if not isinstance(profiles_data, dict) or len(profiles_data) == 0:
        report.error(src, "root", "顶层必须为非空 JSON Object（键为 profile_id）")
        return hero_map

    raw_heroes: List[Any] = moves_data.get("heroes", []) if isinstance(moves_data, dict) and isinstance(moves_data.get("heroes"), list) else []

    seen_move_ids: Dict[str, str] = {}
    used_hero_indices: Set[int] = set()

    for pid, spec in profiles_data.items():
        if pid not in target_profiles:
            continue
        if not isinstance(pid, str) or not PROFILE_ID_RE.match(pid):
            report.error(src, str(pid), "profile_id 必须匹配 `^[a-z][a-z0-9_]*$`")
            continue
        if not isinstance(spec, dict):
            report.error(src, pid, "形态配置必须为 JSON Object")
            continue

        hero_idx = _resolve_hero_index(pid, spec, raw_heroes, pack_fighters)
        if hero_idx is None:
            report.error(
                src,
                f"{pid}.hero",
                "外部角色形态无法解析对应的 `moves.json` 角色下标；请在 `combat-profiles.json` 中显式声明整数 `\"hero\": <index>` 并在 `data/moves.json` 的 `heroes` 中添加对应项",
            )
        elif hero_idx < 0 or hero_idx >= len(raw_heroes):
            report.error(
                src,
                f"{pid}.hero",
                f"`hero` 下标 {hero_idx} 越界（`data/moves.json` 中 `heroes` 长度为 {len(raw_heroes)}）",
            )
        else:
            hero_map[pid] = hero_idx
            used_hero_indices.add(hero_idx)

    valid_heroes = _validate_moves_json(moves_data, used_hero_indices, root, require_png, report)

    for pid in sorted(target_profiles):
        spec = profiles_data.get(pid)
        if not isinstance(spec, dict):
            continue

        title = spec.get("title")
        if not isinstance(title, str) or not title.strip():
            report.error(src, f"{pid}.title", "缺失非空字符串字段 `title`")

        moves = spec.get("moves")
        if not isinstance(moves, dict):
            report.error(src, f"{pid}.moves", "缺失对象字段 `moves`")
            continue

        base_hero_moves: Dict[str, Any] = (
            valid_heroes[hero_map[pid]] if pid in hero_map and hero_map[pid] < len(valid_heroes) else {}
        )

        for slot in REQUIRED_SLOTS:
            subj = f"{pid}.moves.{slot}"
            if slot not in moves:
                report.error(src, subj, f"缺失必需招式槽位 `{slot}`")
                continue

            override = moves[slot]
            if not isinstance(override, dict):
                report.error(src, subj, "槽位配置必须为 JSON Object")
                continue

            name = override.get("name")
            if not isinstance(name, str) or not name.strip():
                report.error(src, f"{subj}.name", "缺失非空招式显示名 `name`")

            move_id = override.get("move_id")
            if not isinstance(move_id, str) or not move_id.startswith(f"{pid}."):
                report.error(src, f"{subj}.move_id", f"`move_id` ({move_id!r}) 必须以 `{pid}.` 为前缀")
            elif len(move_id) <= len(pid) + 1:
                report.error(src, f"{subj}.move_id", f"`move_id` ({move_id!r}) 前缀后不能为空")
            else:
                if move_id in seen_move_ids:
                    report.error(src, f"{subj}.move_id", f"`move_id` `{move_id}` 与 {seen_move_ids[move_id]} 重复")
                else:
                    seen_move_ids[move_id] = subj

            base_move = base_hero_moves.get(slot)
            if not isinstance(base_move, dict):
                if pid in hero_map:
                    report.error(src, subj, f"`data/moves.json` heroes[{hero_map[pid]}] 中不存在基础槽位 `{slot}`")
                merged: Dict[str, Any] = dict(override)
            else:
                merged = dict(base_move)
                merged.update(override)

            _validate_merged_move(src, pid, slot, override, merged, report)

        # 校验未在 REQUIRED_SLOTS 中但额外声明的槽位引用合法性
        for extra_slot, extra_val in moves.items():
            if extra_slot in REQUIRED_SLOTS:
                continue
            if not isinstance(extra_val, dict):
                report.error(src, f"{pid}.moves.{extra_slot}", "额外槽位配置必须为 JSON Object")
            elif base_hero_moves and extra_slot not in base_hero_moves:
                report.error(src, f"{pid}.moves.{extra_slot}", f"额外槽位 `{extra_slot}` 在 `data/moves.json` 中无对应基础定义")

        # 校验双派生路线（route 0 -> 派生3，route 1 -> 派生4）
        routes = spec.get("routes")
        if not isinstance(routes, list) or len(routes) != 2:
            report.error(
                src,
                f"{pid}.routes",
                "`routes` 必须为长度恰好为 2 的二维数组（分别映射 `派生3` 与 `派生4`）",
            )
        else:
            for r_idx, route in enumerate(routes):
                r_subj = f"{pid}.routes[{r_idx}]"
                if not isinstance(route, list) or len(route) < 2:
                    report.error(src, r_subj, "每条派生路线必须为长度 >= 2 的槽位数组")
                    continue
                for step in route:
                    if not isinstance(step, str) or (step != "K" and step not in moves):
                        report.error(
                            src,
                            r_subj,
                            f"派生路线节点 {step!r} 无效（仅允许 `\"K\"` 或本形态 `moves` 内已定义的槽位名）",
                        )

    return hero_map


def _validate_merged_move(
    src: str,
    pid: str,
    slot: str,
    override: Dict[str, Any],
    merged: Dict[str, Any],
    report: ValidationReport,
) -> None:
    subj = f"{pid}.moves.{slot}"
    frames = merged.get("frames", 0)
    if not _is_int(frames) or int(frames) < 0:
        report.error(src, f"{subj}.frames", f"`frames` ({frames!r}) 必须为 >= 0 的整数")
        frames_int = 0
    else:
        frames_int = int(frames)

    damage = merged.get("damage", 0)
    if not _is_num(damage) or float(damage) < 0.0:
        report.error(src, f"{subj}.damage", f"`damage` ({damage!r}) 必须为 >= 0 的数值")

    qi = merged.get("qi", 0)
    if not _is_num(qi) or not (0.0 <= float(qi) <= 300.0):
        report.error(src, f"{subj}.qi", f"`qi` ({qi!r}) 必须位于 [0, 300]")

    hit_frames = merged.get("hit_frames", [])
    if not isinstance(hit_frames, list):
        report.error(src, f"{subj}.hit_frames", "`hit_frames` 必须为整数数组")
    else:
        prev_hf = 0
        for hf in hit_frames:
            if not _is_int(hf) or int(hf) < 1:
                report.error(src, f"{subj}.hit_frames", f"命中帧 {hf!r} 必须为 >= 1 的整数")
                continue
            hf_i = int(hf)
            if hf_i < prev_hf:
                report.error(src, f"{subj}.hit_frames", f"`hit_frames` 必须按升序排列: {hit_frames}")
            if frames_int > 0 and hf_i > frames_int:
                report.error(src, f"{subj}.hit_frames", f"命中帧 {hf_i} 超出总帧数 `frames` ({frames_int})")
            prev_hf = hf_i

    for win_key in ("cancel_window", "hit_cancel_window"):
        if win_key not in merged:
            continue
        win = merged[win_key]
        if not isinstance(win, list) or len(win) not in (0, 2):
            report.error(src, f"{subj}.{win_key}", f"`{win_key}` 必须为空数组 `[]` 或二元区间 `[start, end]`")
        elif len(win) == 2:
            if not (_is_int(win[0]) and _is_int(win[1])) or int(win[0]) < 1 or int(win[0]) > int(win[1]):
                report.error(src, f"{subj}.{win_key}", f"`{win_key}` 区间非法: {win!r}（需满足 1 <= start <= end）")

    is_external = pid not in BUILTIN_SWF_PROFILES
    style = merged.get("style", "")

    # 非旧版 SWF 形态（如 fy2/lg2/lg3 及所有外部新增角色）：普攻五段与 profile_action 必须具备完整帧表与判定距离
    if slot in NORMAL_SLOTS and (is_external or "frames" in override or "reach" in override):
        if frames_int <= 0:
            report.error(src, f"{subj}.frames", "五段普攻必须声明正整数 `frames`")
        if not isinstance(hit_frames, list) or len(hit_frames) == 0:
            report.error(src, f"{subj}.hit_frames", "五段普攻必须包含至少一个命中帧 `hit_frames`")
        reach = merged.get("reach")
        if is_external and (not _is_num(reach) or float(reach) <= 0.0):
            report.error(src, f"{subj}.reach", "非内置 SWF 形态的五段普攻必须声明正数 `reach`")

    if style == "profile_action" and slot != "招2":
        for req_num in ("startup", "active"):
            val = merged.get(req_num)
            if not _is_int(val) or int(val) < 1:
                report.error(src, f"{subj}.{req_num}", f"`style == 'profile_action'` 时 `{req_num}` 必须为 >= 1 的整数")
        rec = merged.get("recovery")
        if not _is_int(rec) or int(rec) < 0:
            report.error(src, f"{subj}.recovery", "`style == 'profile_action'` 时 `recovery` 必须为 >= 0 的整数")
        reach = merged.get("reach")
        if not _is_num(reach) or float(reach) <= 0.0:
            report.error(src, f"{subj}.reach", "`style == 'profile_action'` 时 `reach` 必须为 > 0 的数值")
        if frames_int <= 0:
            report.error(src, f"{subj}.frames", "`style == 'profile_action'` 时 `frames` 必须 > 0")
        if not isinstance(hit_frames, list) or len(hit_frames) == 0:
            report.error(src, f"{subj}.hit_frames", "`style == 'profile_action'`（非当身槽）必须包含非空 `hit_frames`")


def _validate_fighter_scale(
    scale_data: Any,
    all_combat_profiles: Set[str],
    target_profiles: Set[str],
    filter_single_profile: bool,
    report: ValidationReport,
) -> None:
    src = "data/config/fighter-scale.json"
    if not isinstance(scale_data, dict):
        report.error(src, "root", "顶层必须为 JSON Object")
        return

    scale_profiles = scale_data.get("profiles")
    if not isinstance(scale_profiles, dict) or len(scale_profiles) == 0:
        report.error(src, "profiles", "`profiles` 必须为非空 JSON Object")
        return

    if not filter_single_profile:
        for orphan in sorted(set(scale_profiles.keys()) - all_combat_profiles):
            report.error(src, f"profiles.{orphan}", f"`fighter-scale.json` 存在未在 `combat-profiles.json` 注册的孤立形态 `{orphan}`")

    stage4b_scales_by_base: Dict[str, List[Tuple[str, float]]] = {}

    for pid in sorted(target_profiles):
        subj = f"profiles.{pid}"
        if pid not in scale_profiles:
            report.error(src, subj, f"缺失形态 `{pid}` 的缩放与基准点配置")
            continue

        entry = scale_profiles[pid]
        if not isinstance(entry, dict):
            report.error(src, subj, "缩放条目必须为 JSON Object")
            continue

        height = entry.get("world_standing_height")
        if not _is_num(height) or not (48.0 <= float(height) <= 200.0):
            report.error(src, f"{subj}.world_standing_height", f"`world_standing_height` ({height!r}) 必须位于 [48, 200] 区间")

        ref = entry.get("reference")
        if (
            not isinstance(ref, list)
            or len(ref) != 2
            or not isinstance(ref[0], str)
            or not ref[0].strip()
            or not _is_int(ref[1])
            or int(ref[1]) < 0
        ):
            report.error(src, f"{subj}.reference", "`reference` 必须为 `[atlas_key: str, cell_index: int >= 0]`")

        legacy_root = entry.get("legacy_root")
        if not _is_point2d(legacy_root, max_bound=256.0):
            report.error(src, f"{subj}.legacy_root", "`legacy_root` 必须为 `[x, y]` 坐标（0..256）")

        s2w = entry.get("source_to_world")
        if not isinstance(s2w, dict) or len(s2w) == 0:
            report.error(src, f"{subj}.source_to_world", "`source_to_world` 必须为非空对象")
        else:
            for req_scale in ("stage4b", "legacy"):
                if req_scale not in s2w:
                    report.error(src, f"{subj}.source_to_world.{req_scale}", f"缺失必需缩放系数 `{req_scale}`")
            for k, val in s2w.items():
                if not _is_num(val) or not (0.001 <= float(val) <= 0.1):
                    report.error(src, f"{subj}.source_to_world.{k}", f"缩放系数 `{k}` ({val!r}) 必须位于 [0.001, 0.1]")
            if _is_num(s2w.get("stage4b")):
                base = re.sub(r"\d+$", "", pid)
                stage4b_scales_by_base.setdefault(base, []).append((pid, float(s2w["stage4b"])))

        horn = entry.get("dragon_horn_top")
        if horn is not None and (not _is_num(horn) or not (0.0 <= float(horn) <= 256.0)):
            report.error(src, f"{subj}.dragon_horn_top", "`dragon_horn_top` 必须为 `null` 或 0..256 数值")

        landmarks = entry.get("baseline_landmarks")
        if not isinstance(landmarks, dict):
            report.error(src, f"{subj}.baseline_landmarks", "缺失对象字段 `baseline_landmarks`")
            continue

        missing_lm = [lm for lm in REQUIRED_BASELINE_LANDMARKS if lm not in landmarks]
        if missing_lm:
            report.error(src, f"{subj}.baseline_landmarks", f"缺失必需解剖基准点: {', '.join(missing_lm)}")
        else:
            coords_ok = True
            for lm in REQUIRED_BASELINE_LANDMARKS:
                if not _is_point2d(landmarks[lm], max_bound=256.0):
                    report.error(src, f"{subj}.baseline_landmarks.{lm}", f"基准点 `{lm}` 必须为 `[x, y]` 像素坐标（0..256）")
                    coords_ok = False
            if coords_ok:
                brow_y = float(landmarks["brow"][1])
                chin_y = float(landmarks["chin"][1])
                hip_y = float(landmarks["hip"][1])
                foot_y = float(landmarks["foot"][1])
                if not (brow_y < chin_y < hip_y < foot_y):
                    report.error(
                        src,
                        f"{subj}.baseline_landmarks",
                        f"基准点纵向拓扑倒置（需满足 brow.y < chin.y < hip.y < foot.y，当前为 {brow_y} / {chin_y} / {hip_y} / {foot_y}）",
                    )

    # 同角色多形态间 stage4b 缩放一致性校验
    for base, items in stage4b_scales_by_base.items():
        if len(items) < 2:
            continue
        vals = [v for _, v in items]
        lo, hi = min(vals), max(vals)
        if lo > 0 and (hi - lo) / lo > 0.20:
            detail = ", ".join(f"{p}={v:.6f}" for p, v in items)
            report.error(src, f"consistency.{base}", f"同一角色各形态 `source_to_world.stage4b` 偏差超过 20%: {detail}")


def _validate_stage4b_assets(
    assets_data: Any,
    anim_data: Any,
    all_combat_profiles: Set[str],
    target_profiles: Set[str],
    filter_single_profile: bool,
    root: Path,
    assets_dir: Optional[Path],
    require_png: bool,
    report: ValidationReport,
) -> None:
    src = "data/config/stage4b-assets.json"
    if not isinstance(assets_data, list) or len(assets_data) == 0:
        report.error(src, "root", "顶层必须为非空数组")
        return

    by_id: Dict[str, Dict[str, Any]] = {}
    by_file: Dict[str, str] = {}

    for idx, item in enumerate(assets_data):
        subj = f"items[{idx}]"
        if not isinstance(item, dict):
            report.error(src, subj, "资产条目必须为 JSON Object")
            continue

        aid = item.get("id")
        if not isinstance(aid, str) or not aid.strip():
            report.error(src, f"{subj}.id", "缺失非空字符串 `id`")
            continue
        subj = aid

        if aid in by_id:
            report.error(src, subj, f"资产 `id` 重复: `{aid}`")
        by_id[aid] = item

        prof = item.get("profile")
        if not isinstance(prof, str) or prof not in all_combat_profiles:
            report.error(src, f"{subj}.profile", f"资产引用的形态 `{prof}` 未在 `combat-profiles.json` 中定义")

        kind = item.get("kind")
        if kind not in ("idle", "strike", "link", "fx"):
            report.error(src, f"{subj}.kind", f"未知资产类型 `kind`: {kind!r}（仅允许 idle / strike / link / fx）")

        for str_key in ("title", "spec"):
            if not isinstance(item.get(str_key), str) or not item[str_key].strip():
                report.error(src, f"{subj}.{str_key}", f"缺失非空字符串 `{str_key}`")

        fname = item.get("file")
        if not isinstance(fname, str) or fname != f"{aid}.png":
            report.error(src, f"{subj}.file", f"`file` ({fname!r}) 必须严格等于 `{aid}.png`")
        else:
            if fname in by_file:
                report.error(src, f"{subj}.file", f"文件名 `{fname}` 与资产 `{by_file[fname]}` 冲突")
            by_file[fname] = aid

        cols = item.get("columns")
        rows = item.get("rows")
        layout = item.get("layout")
        if not (_is_int(cols) and _is_int(rows)) or int(cols) < 1 or int(rows) < 1:
            report.error(src, f"{subj}.grid", "`columns` 与 `rows` 必须为正整数")
        else:
            expected_layout = f"{int(cols)}x{int(rows)}"
            if layout != expected_layout:
                report.error(src, f"{subj}.layout", f"`layout` ({layout!r}) 与 `{expected_layout}` 不一致")
            expected_grid = (5, 2) if kind == "strike" else (4, 2)
            if (int(cols), int(rows)) != expected_grid:
                report.error(
                    src,
                    f"{subj}.grid",
                    f"`kind == {kind!r}` 的图集规格必须为 {expected_grid[0]}x{expected_grid[1]}，当前为 {cols}x{rows}",
                )

        cell = item.get("cell")
        if not isinstance(cell, list) or cell != [256, 256]:
            report.error(src, f"{subj}.cell", f"E 系列原图单格尺寸 `cell` 必须固定为 `[256, 256]`，当前为 {cell!r}")

    # 校验 prior 前置参考图引用完整性（支持以中文顿号、逗号或空白分隔的多参考图写法，如 "E-fy-j1.png、E-fy-j2.png"）
    for aid, item in by_id.items():
        if filter_single_profile and item.get("profile") not in target_profiles:
            continue
        prior = item.get("prior", "")
        if prior is None:
            prior = ""
        if not isinstance(prior, str):
            report.error(src, f"{aid}.prior", "`prior` 必须为字符串")
        elif prior.strip() != "":
            tokens = [tok.strip() for tok in re.split(r"[、,;\s]+", prior.strip()) if tok.strip()]
            for tok in tokens:
                if tok not in by_file:
                    report.error(src, f"{aid}.prior", f"`prior` 引用的参考资产 `{tok}` 未在 `stage4b-assets.json` 中注册")

    # 校验每个目标形态的 10 张标准 E 系列动作图集是否齐全
    for pid in sorted(target_profiles):
        for suffix, expected_kind, expected_grid in EXPECTED_STAGE4B_SHEETS:
            expected_id = f"E-{pid}-{suffix}"
            if expected_id not in by_id:
                report.error(
                    src,
                    f"profile.{pid}",
                    f"缺失形态 `{pid}` 必需的 E 系列资产定义 `{expected_id}` (kind={expected_kind}, layout={expected_grid[0]}x{expected_grid[1]})",
                )
                continue
            item = by_id[expected_id]
            if item.get("profile") != pid:
                report.error(src, expected_id, f"`profile` 应为 `{pid}`，实际为 {item.get('profile')!r}")
            if item.get("kind") != expected_kind:
                report.error(src, expected_id, f"`kind` 应为 `{expected_kind}`，实际为 {item.get('kind')!r}")

    # 若仓库存在 data/config/stage4b-animation.json，交叉校验其动作表与资产表一致性
    if isinstance(anim_data, dict):
        _validate_stage4b_animation_sync(anim_data, by_id, target_profiles, report)

    # 若仓库存在已安装图集 manifest.json 或显式指定 --assets-dir / --require-png，校验 PNG 实体文件与锚点
    _validate_png_and_anchors(by_id, target_profiles, root, assets_dir, require_png, report)


def _validate_stage4b_animation_sync(
    anim_data: Dict[str, Any],
    by_id: Dict[str, Dict[str, Any]],
    target_profiles: Set[str],
    report: ValidationReport,
) -> None:
    src = "data/config/stage4b-animation.json"
    anim_profiles = anim_data.get("profiles")
    if not isinstance(anim_profiles, dict):
        report.error(src, "profiles", "`profiles` 必须为 JSON Object")
        return

    for pid in sorted(target_profiles):
        if pid not in anim_profiles:
            report.error(src, f"profiles.{pid}", f"形态 `{pid}` 未在 `stage4b-animation.json` 的 `profiles` 中同步注册")
            continue
        p_anim = anim_profiles[pid]
        if not isinstance(p_anim, dict):
            report.error(src, f"profiles.{pid}", "动画配置必须为 JSON Object")
            continue

        idle = p_anim.get("idle")
        if not isinstance(idle, dict) or idle.get("id") not in by_id:
            report.error(src, f"profiles.{pid}.idle", "`idle.id` 缺失或未在 `stage4b-assets.json` 中注册")

        strikes = p_anim.get("strikes")
        if not isinstance(strikes, dict):
            report.error(src, f"profiles.{pid}.strikes", "缺失 `strikes` 对象")
        else:
            for slot in NORMAL_SLOTS:
                s_item = strikes.get(slot)
                if not isinstance(s_item, dict) or s_item.get("id") not in by_id:
                    report.error(src, f"profiles.{pid}.strikes.{slot}", f"普攻 `{slot}` 未关联有效的 `stage4b-assets.json` 资产 ID")

        links = p_anim.get("links")
        if not isinstance(links, dict):
            report.error(src, f"profiles.{pid}.links", "缺失 `links` 对象")
        else:
            for slot in NORMAL_SLOTS[1:]:
                l_item = links.get(slot)
                if not isinstance(l_item, dict) or l_item.get("id") not in by_id:
                    report.error(src, f"profiles.{pid}.links.{slot}", f"过渡段 `{slot}` 未关联有效的 `stage4b-assets.json` 资产 ID")


def _validate_png_and_anchors(
    by_id: Dict[str, Dict[str, Any]],
    target_profiles: Set[str],
    root: Path,
    assets_dir: Optional[Path],
    require_png: bool,
    report: ValidationReport,
) -> None:
    runtime_dir = root / "art" / "pixel" / "stage4b"
    manifest_path = runtime_dir / "manifest.json"
    if manifest_path.is_file():
        manifest = _load_json(manifest_path, "art/pixel/stage4b/manifest.json", report, required=False)
        if isinstance(manifest, dict) and isinstance(manifest.get("assets"), dict):
            for aid in manifest["assets"]:
                if aid not in by_id:
                    report.error("art/pixel/stage4b/manifest.json", str(aid), "已安装清单中存在未注册于 `stage4b-assets.json` 的资产 ID")
                    continue
                if by_id[aid].get("profile") not in target_profiles:
                    continue
                png_path = runtime_dir / f"{aid}.png"
                if not png_path.is_file():
                    report.error("art/pixel/stage4b/manifest.json", str(aid), f"清单声明已安装，但缺失运行图集文件: {png_path}")
                else:
                    _check_single_png(png_path, by_id[aid], allow_runtime_half=True, report=report)

    search_dir = assets_dir if assets_dir is not None else (runtime_dir if require_png else None)
    if search_dir is None:
        return

    if not search_dir.is_dir():
        report.error("assets-dir", str(search_dir), f"指定的资产目录不存在: {search_dir}")
        return

    for aid, item in sorted(by_id.items()):
        if item.get("profile") not in target_profiles:
            continue
        candidate = search_dir / str(item["file"])
        if not candidate.is_file():
            alt = search_dir / f"{aid}.png"
            candidate = alt

        if not candidate.is_file():
            if require_png or assets_dir is not None:
                report.error("stage4b-png", aid, f"缺失透明 PNG 图集文件: {search_dir / str(item['file'])}")
            continue

        _check_single_png(candidate, item, allow_runtime_half=(assets_dir is None), report=report)

        anchor_path = candidate.with_name(f"{aid}-anchors.json")
        if anchor_path.is_file():
            _check_anchors_file(anchor_path, item, report)


def _check_single_png(
    png_path: Path,
    item: Dict[str, Any],
    allow_runtime_half: bool,
    report: ValidationReport,
) -> None:
    aid = str(item["id"])
    ok, err, w, h, bit_depth, color_type = _inspect_png_header(png_path)
    if not ok:
        report.error("stage4b-png", aid, f"{png_path.name}: {err}")
        return
    if color_type != 6 or bit_depth != 8:
        report.error(
            "stage4b-png",
            aid,
            f"{png_path.name}: 必须为 8-bit RGBA 透明通道 PNG (bit_depth=8, color_type=6)，当前为 bit_depth={bit_depth}, color_type={color_type}",
        )
    cols = int(item.get("columns", 4))
    rows = int(item.get("rows", 2))
    expected_raw = (cols * 256, rows * 256)
    expected_rt = (cols * 128, rows * 128)
    valid_sizes = {expected_raw, expected_rt} if allow_runtime_half else {expected_raw}
    if (w, h) not in valid_sizes:
        size_desc = f"{expected_raw[0]}x{expected_raw[1]}" + (f" 或运行态 {expected_rt[0]}x{expected_rt[1]}" if allow_runtime_half else "")
        report.error("stage4b-png", aid, f"{png_path.name}: 图像尺寸 {w}x{h} 不符合规格（期望 {size_desc}）")


def _check_anchors_file(anchor_path: Path, item: Dict[str, Any], report: ValidationReport) -> None:
    aid = str(item["id"])
    data = _load_json(anchor_path, anchor_path.name, report, required=True)
    if data is None:
        return
    expected_cells = int(item.get("columns", 4)) * int(item.get("rows", 2))
    frames = data.get("frames") if isinstance(data, dict) and "frames" in data else data
    if not isinstance(frames, list) or len(frames) != expected_cells:
        report.error(anchor_path.name, aid, f"标点数组长度必须等于总格数 {expected_cells}")
        return
    req_keys: Sequence[str] = REQUIRED_FX_ANCHORS if item.get("kind") == "fx" else REQUIRED_ACTOR_ANCHORS
    for idx, cell_marks in enumerate(frames):
        if not isinstance(cell_marks, dict):
            report.error(anchor_path.name, f"{aid}[{idx}]", "单格标点必须为 JSON Object")
            continue
        missing = [k for k in req_keys if k not in cell_marks]
        if missing:
            report.error(anchor_path.name, f"{aid}[{idx}]", f"缺失必需标点键: {', '.join(missing)}")
            continue
        for k in req_keys:
            if not _is_point2d(cell_marks[k], max_bound=256.0):
                report.error(anchor_path.name, f"{aid}[{idx}].{k}", f"标点 `{k}` 必须为 `[x, y]` 坐标（0..256）")


def validate_sdk(
    root: Path,
    profile_filter: Optional[str] = None,
    assets_dir: Optional[Path] = None,
    require_png: bool = False,
) -> Tuple[ValidationReport, Dict[str, Any]]:
    report = ValidationReport()

    profiles_path = root / "data" / "config" / "combat-profiles.json"
    moves_path = root / "data" / "moves.json"
    scale_path = root / "data" / "config" / "fighter-scale.json"
    assets_path = root / "data" / "config" / "stage4b-assets.json"
    anim_path = root / "data" / "config" / "stage4b-animation.json"
    packs_path = root / "data" / "config" / "packs.json"

    profiles_data = _load_json(profiles_path, "data/config/combat-profiles.json", report, required=True)
    moves_data = _load_json(moves_path, "data/moves.json", report, required=True)
    scale_data = _load_json(scale_path, "data/config/fighter-scale.json", report, required=True)
    assets_data = _load_json(assets_path, "data/config/stage4b-assets.json", report, required=True)
    anim_data = _load_json(anim_path, "data/config/stage4b-animation.json", report, required=False) if anim_path.is_file() else None
    packs_data = _load_json(packs_path, "data/config/packs.json", report, required=False) if packs_path.is_file() else None

    if any(x is None for x in (profiles_data, moves_data, scale_data, assets_data)):
        return report, {"profiles_checked": [], "assets_total": 0}

    all_combat_profiles: Set[str] = set(profiles_data.keys()) if isinstance(profiles_data, dict) else set()
    if profile_filter:
        if profile_filter not in all_combat_profiles:
            report.error("cli", "--profile", f"指定的形态 `{profile_filter}` 不存在于 `data/config/combat-profiles.json`")
            return report, {"profiles_checked": [], "assets_total": 0}
        target_profiles = {profile_filter}
    else:
        target_profiles = set(all_combat_profiles)

    pack_fighters: Optional[List[str]] = None
    if isinstance(packs_data, dict) and isinstance(packs_data.get("fighters"), list):
        pack_fighters = [str(x) for x in packs_data["fighters"]]

    _validate_combat_profiles(
        profiles_data=profiles_data,
        moves_data=moves_data,
        pack_fighters=pack_fighters,
        target_profiles=target_profiles,
        root=root,
        require_png=require_png,
        report=report,
    )

    _validate_fighter_scale(
        scale_data=scale_data,
        all_combat_profiles=all_combat_profiles,
        target_profiles=target_profiles,
        filter_single_profile=bool(profile_filter),
        report=report,
    )

    _validate_stage4b_assets(
        assets_data=assets_data,
        anim_data=anim_data,
        all_combat_profiles=all_combat_profiles,
        target_profiles=target_profiles,
        filter_single_profile=bool(profile_filter),
        root=root,
        assets_dir=assets_dir,
        require_png=require_png,
        report=report,
    )

    summary = {
        "root": str(root.resolve()),
        "profiles_checked": sorted(target_profiles),
        "slots_per_profile": len(REQUIRED_SLOTS),
        "assets_total": len(assets_data) if isinstance(assets_data, list) else 0,
        "error_count": len(report.errors),
        "warning_count": len(report.warnings),
    }
    return report, summary


def _auto_detect_root(explicit_root: Optional[str]) -> Path:
    if explicit_root:
        return Path(explicit_root).resolve()
    cwd = Path.cwd().resolve()
    if (cwd / "data" / "config" / "combat-profiles.json").is_file():
        return cwd
    script_parent = Path(__file__).resolve().parent.parent
    if (script_parent / "data" / "config" / "combat-profiles.json").is_file():
        return script_parent
    return cwd


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="《宿命决战·王庭之战（fate-v5）》外部角色与形态 Character SDK 合规校验脚本（零第三方依赖）"
    )
    parser.add_argument("--root", type=str, default=None, help="项目根目录（默认自动检测当前目录或脚本上级目录）")
    parser.add_argument("--profile", type=str, default=None, help="仅校验指定 profile_id（例如 fy / lg2 / 新角色 ID）")
    parser.add_argument("--assets-dir", type=str, default=None, help="待验收的 E 系列透明 PNG 原图与 -anchors.json 所在目录")
    parser.add_argument("--require-png", action="store_true", help="强制要求所有关联的 E 系列透明 PNG 实体文件已落盘且尺寸/通道合规")
    parser.add_argument("--json", action="store_true", help="以 JSON 格式输出完整质检报告")
    args = parser.parse_args(argv)

    root = _auto_detect_root(args.root)
    assets_dir = Path(args.assets_dir).resolve() if args.assets_dir else None

    report, summary = validate_sdk(
        root=root,
        profile_filter=args.profile,
        assets_dir=assets_dir,
        require_png=args.require_png,
    )

    if args.json:
        payload = {
            "ok": report.ok,
            "summary": summary,
            "errors": report.errors,
            "warnings": report.warnings,
        }
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0 if report.ok else 1

    print("=== Character SDK 合规校验报告 ===")
    print(f"项目根目录 : {summary.get('root', root)}")
    print(f"校验形态列表: {', '.join(summary['profiles_checked']) if summary['profiles_checked'] else '(无)'}")
    print(f"E 系列注册项: {summary['assets_total']} 项")

    for warning in report.warnings:
        print(warning)

    if report.ok:
        print(
            f"[PASS] 全部 {len(summary['profiles_checked'])} 个形态通过 Character SDK 规范校验"
            f"（每形态 {summary['slots_per_profile']} 个招式槽位 + 缩放基准 + 10 张 E 系列图集映射完整）。"
        )
        return 0

    print(f"\n发现 {len(report.errors)} 处 SDK 规范错误：", file=sys.stderr)
    for idx, err in enumerate(report.errors, 1):
        print(f"  {idx:02d}. {err}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
