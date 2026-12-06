#!/usr/bin/env python3
"""
《宿命决战·王庭之战（fate-v5）》Stage 4D 手感与体型防作弊总质检脚本
文件位置：tools/audit-stage4d-feel-and-scale.py

零第三方依赖（纯 Python 3 标准库），强制核查以下 8 条硬指标：
  1. pose_resolver.gd 中不得再按单帧 crown 动态计算 1.0 / span 缩放；
  2. camera_rig.gd 中 punch_zoom 不得再放大屏幕投影，且 zoom_factor 不得随 abs(a.y - b.y) 瞬缩；
  3. 若存在 metrics/scale.csv，直接核查完整轮廓 height_with_hair_horns 在同形态不同动作间波动必须 <= 5%（严禁再用去角高度蒙混）；
  4. lg_berserk_ticks == 480、lg3 damage_multiplier >= 1.28、damage_taken_multiplier <= 0.70；
  5. fy2 revive_hp == 0.50、damage_multiplier >= 1.30、damage_taken_multiplier >= 1.25，且 fighter.gd 中已无 factor *= 0.65 的错误减伤；
  6. dash >= 300、landing_recovery_ticks == 0、normal_chain_buffer_ticks >= 4；
  7. 砍1..砍4 的 step <= 2.2；
  8. 校验 fighter_ai.gd 不含非确定性函数调用。

任一指标不通过即输出详细错误定位并执行 sys.exit(1)。
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Set, Tuple

NORMAL_STEP_SLOTS: Tuple[str, ...] = ("砍1", "砍2", "砍3", "砍4")
MAX_SILHOUETTE_DRIFT: float = 0.05
MAX_NORMAL_STEP: float = 2.2


class AuditReport:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.warnings: List[str] = []
        self.passed_checks: List[str] = []

    def fail(self, rule_id: int, target: str, detail: str) -> None:
        self.errors.append(f"[FAIL][指标{rule_id}] {target}: {detail}")

    def warn(self, rule_id: int, target: str, detail: str) -> None:
        self.warnings.append(f"[WARN][指标{rule_id}] {target}: {detail}")

    def mark_pass(self, rule_id: int, summary: str) -> None:
        self.passed_checks.append(f"[PASS][指标{rule_id}] {summary}")

    @property
    def ok(self) -> bool:
        return len(self.errors) == 0


def _is_num(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(float(value))


def _resolve_default_root() -> Path:
    script_dir = Path(__file__).resolve().parent
    candidate = script_dir.parent
    if (candidate / "scripts").is_dir() or (candidate / "data").is_dir():
        return candidate
    return Path.cwd().resolve()


def _find_first_existing(root: Path, rel_candidates: Sequence[str]) -> Optional[Path]:
    for rel in rel_candidates:
        p = root / rel
        if p.is_file():
            return p
    return None


def _read_text(path: Path, rule_id: int, label: str, report: AuditReport) -> Optional[str]:
    if not path.is_file():
        report.fail(rule_id, label, f"缺失必需文件: {path}")
        return None
    try:
        raw = path.read_bytes()
        return raw.decode("utf-8-sig") if raw.startswith(b"\xef\xbb\xbf") else raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        report.fail(rule_id, label, f"UTF-8 解码失败 ({path}): {exc}")
        return None


def _read_json(path: Optional[Path], rule_id: int, label: str, report: AuditReport) -> Optional[Any]:
    if path is None or not path.is_file():
        report.fail(rule_id, label, f"缺失必需 JSON 配置文件: {label}")
        return None
    text = _read_text(path, rule_id, label, report)
    if text is None:
        return None
    try:
        return json.loads(text)
    except json.JSONDecodeError as exc:
        report.fail(rule_id, label, f"JSON 语法错误 ({path}:{exc.lineno}:{exc.colno}): {exc.msg}")
        return None


def _strip_gd_comments(source: str) -> str:
    """剥离 GDScript 行尾注释，同时保留字符串字面量与原始行号。"""
    out_lines: List[str] = []
    for line in source.splitlines():
        buf: List[str] = []
        in_quote: Optional[str] = None
        escape = False
        for ch in line:
            if in_quote is not None:
                buf.append(ch)
                if escape:
                    escape = False
                elif ch == "\\":
                    escape = True
                elif ch == in_quote:
                    in_quote = None
            else:
                if ch in ('"', "'"):
                    in_quote = ch
                    buf.append(ch)
                elif ch == "#":
                    break
                else:
                    buf.append(ch)
        out_lines.append("".join(buf))
    return "\n".join(out_lines)


def _mask_gd_strings_and_comments(source: str) -> str:
    """剥离注释并将字符串字面量内部替换为空格，避免字符串内容误触发标识符扫描。"""
    code = _strip_gd_comments(source)
    out_lines: List[str] = []
    for line in code.splitlines():
        buf: List[str] = []
        in_quote: Optional[str] = None
        escape = False
        for ch in line:
            if in_quote is not None:
                if escape:
                    escape = False
                    buf.append(" ")
                elif ch == "\\":
                    escape = True
                    buf.append(" ")
                elif ch == in_quote:
                    in_quote = None
                    buf.append(ch)
                else:
                    buf.append(" ")
            else:
                if ch in ('"', "'"):
                    in_quote = ch
                    buf.append(ch)
                else:
                    buf.append(ch)
        out_lines.append("".join(buf))
    return "\n".join(out_lines)


def _extract_gd_functions(code_no_comments: str) -> Dict[str, Tuple[int, str]]:
    """提取顶层 GDScript 函数体：{func_name: (start_line_1based, body_text)}。"""
    funcs: Dict[str, Tuple[int, List[str]]] = {}
    current_name: Optional[str] = None
    lines = code_no_comments.splitlines()
    func_header_re = re.compile(r"^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")
    top_decl_re = re.compile(r"^(?:const|var|signal|enum|class|class_name|extends|@)\b")

    for idx, line in enumerate(lines, start=1):
        m = func_header_re.match(line)
        if m:
            current_name = m.group(1)
            funcs[current_name] = (idx, [line])
            continue
        if current_name is not None:
            stripped = line.strip()
            if stripped != "" and not line.startswith(("\t", " ")) and top_decl_re.match(line):
                current_name = None
            else:
                funcs[current_name][1].append(line)

    return {name: (start, "\n".join(body)) for name, (start, body) in funcs.items()}


def _find_profile_metric(profile: Dict[str, Any], key: str) -> Tuple[Optional[Any], str]:
    """在 profile 的 transform_rule / combat_traits / 顶层查找数值字段。"""
    tr = profile.get("transform_rule")
    if isinstance(tr, dict) and key in tr:
        return tr[key], f"transform_rule.{key}"
    ct = profile.get("combat_traits")
    if isinstance(ct, dict) and key in ct:
        return ct[key], f"combat_traits.{key}"
    if key in profile:
        return profile[key], key
    return None, f"transform_rule.{key}"


# ============================================================================
# 指标 1：pose_resolver.gd 不得再按单帧 crown 动态计算 1.0 / span 缩放
# ============================================================================
def check_rule_1_pose_resolver(root: Path, report: AuditReport) -> None:
    before = len(report.errors)
    path = root / "scripts" / "battle" / "pose_resolver.gd"
    raw = _read_text(path, 1, "scripts/battle/pose_resolver.gd", report)
    if raw is None:
        return

    code = _strip_gd_comments(raw)
    funcs = _extract_gd_functions(code)

    # 1) 全文件扫描 1.0 / span 或 1 / (foot.y - crown.y) 动态倒数缩放
    recip_span_re = re.compile(r"\b1(?:\.0+)?\s*/\s*span\b")
    direct_crown_div_re = re.compile(
        r"/\s*\(?\s*(?:float\s*\(\s*)?sample(?:\.foot\.y|\[['\"]foot['\"]\]\.y)\s*-\s*sample(?:\.crown\.y|\[['\"]crown['\"]\]\.y)"
    )

    for lineno, line in enumerate(code.splitlines(), start=1):
        if recip_span_re.search(line):
            report.fail(
                1,
                f"pose_resolver.gd:{lineno}",
                f"检测到按单帧 span 动态倒数缩放 `1.0 / span`: `{line.strip()}`",
            )
        if direct_crown_div_re.search(line):
            report.fail(
                1,
                f"pose_resolver.gd:{lineno}",
                f"检测到直接按单帧 `foot.y - crown.y` 计算动态缩放: `{line.strip()}`",
            )

    # 2) 检查缩放计算核心函数（source_factor / fighter_pixel_scale / actor_pose）不得用 crown 参与缩放因子推导
    for fn_name in ("source_factor", "fighter_pixel_scale"):
        if fn_name not in funcs:
            continue
        start_line, body = funcs[fn_name]
        for offset, line in enumerate(body.splitlines()):
            if re.search(r"\bcrown\b", line):
                report.fail(
                    1,
                    f"pose_resolver.gd:{start_line + offset} ({fn_name})",
                    f"缩放函数 `{fn_name}()` 中仍引用单帧 `crown` 参与比例计算: `{line.strip()}`",
                )

    if "actor_pose" in funcs:
        start_line, body = funcs["actor_pose"]
        for offset, line in enumerate(body.splitlines()):
            if ("source_to_world" in line or "render_scale" in line) and re.search(r"\bcrown\b|\bspan\b", line):
                report.fail(
                    1,
                    f"pose_resolver.gd:{start_line + offset} (actor_pose)",
                    f"`actor_pose()` 仍在用单帧 `crown/span` 覆盖缩放比例: `{line.strip()}`",
                )

    if len(report.errors) == before:
        report.mark_pass(1, "pose_resolver.gd 已移除基于单帧 crown 的 `1.0 / span` 动态缩放")


# ============================================================================
# 指标 2：camera_rig.gd 中 punch_zoom 不得放大屏幕投影，且 zoom_factor 不得随 abs(a.y - b.y) 瞬缩
# ============================================================================
def check_rule_2_camera_rig(root: Path, report: AuditReport) -> None:
    before = len(report.errors)
    path = root / "scripts" / "battle" / "camera_rig.gd"
    raw = _read_text(path, 2, "scripts/battle/camera_rig.gd", report)
    if raw is None:
        return

    code = _strip_gd_comments(raw)
    funcs = _extract_gd_functions(code)

    # 2A) punch_zoom 不得参与屏幕投影放大（projection_scale / scr 或任何乘加缩放表达式）
    for fn_name in ("projection_scale", "scr"):
        if fn_name in funcs:
            start_line, body = funcs[fn_name]
            for offset, line in enumerate(body.splitlines()):
                if re.search(r"\bpunch_zoom\b", line):
                    report.fail(
                        2,
                        f"camera_rig.gd:{start_line + offset} ({fn_name})",
                        f"`{fn_name}()` 中仍使用 `punch_zoom` 放大屏幕投影: `{line.strip()}`",
                    )

    punch_scale_expr_re = re.compile(
        r"(?:\*\s*\([^)]*\bpunch_zoom\b|\bpunch_zoom\b\s*\*\s*0\.\d+|0\.\d+\s*\*\s*(?:arena\.)?punch_zoom\b|zoom_factor\s*[\*\+]\s*[^#\n]*\bpunch_zoom\b)"
    )
    for lineno, line in enumerate(code.splitlines(), start=1):
        if punch_scale_expr_re.search(line):
            report.fail(
                2,
                f"camera_rig.gd:{lineno}",
                f"检测到 `punch_zoom` 参与投影缩放计算: `{line.strip()}`",
            )

    # 2B) zoom_factor 不得随 abs(a.y - b.y) / 纵向高度差瞬缩
    vert_diff_re = re.compile(
        r"(?:absf?\s*\(\s*(?:a\.y\s*-\s*b\.y|b\.y\s*-\s*a\.y)\s*\)|"
        r"\(\s*(?:a\.y\s*-\s*b\.y|b\.y\s*-\s*a\.y)\s*\)|"
        r"maxf?\s*\(\s*a\.y\s*,\s*b\.y\s*\)\s*-\s*minf?\s*\(\s*a\.y\s*,\s*b\.y\s*\))"
    )
    assign_re = re.compile(r"^\s*(?:var\s+)?([A-Za-z_][A-Za-z0-9_\.]*)\s*[:+\-\*/]?=\s*(.+)$")

    target_blocks: List[Tuple[int, str]] = []
    if "update_camera" in funcs:
        target_blocks.append(funcs["update_camera"])
    else:
        target_blocks.append((1, code))

    for start_line, block in target_blocks:
        tainted_vars: Set[str] = set()
        for offset, line in enumerate(block.splitlines()):
            lineno = start_line + offset
            has_direct_vert = bool(vert_diff_re.search(line))
            m = assign_re.match(line)
            if m:
                lhs, rhs = m.group(1).strip(), m.group(2).strip()
                rhs_uses_taint = has_direct_vert or any(
                    re.search(rf"\b{re.escape(tv)}\b", rhs) for tv in tainted_vars
                )
                if rhs_uses_taint:
                    tainted_vars.add(lhs)
                    if lhs.endswith("zoom_factor") or lhs == "zoom_factor":
                        report.fail(
                            2,
                            f"camera_rig.gd:{lineno}",
                            f"`{lhs}` 仍依赖纵向高度差 `abs(a.y - b.y)` 进行缩放: `{line.strip()}`",
                        )
            elif "zoom_factor" in line and has_direct_vert:
                report.fail(
                    2,
                    f"camera_rig.gd:{lineno}",
                    f"`zoom_factor` 直接随 `abs(a.y - b.y)` 变化: `{line.strip()}`",
                )

            # 额外检查 minf(goal, lerpf(... zoom_factor ...)) 瞬缩写法与纵向 286/height 耦合
            if re.search(r"zoom_factor\s*=\s*minf?\s*\(\s*[A-Za-z0-9_\.]+\s*,\s*lerpf?\s*\(", line):
                if tainted_vars:
                    report.fail(
                        2,
                        f"camera_rig.gd:{lineno}",
                        f"`zoom_factor` 使用 `minf(goal, lerpf(...))` 配合纵向高度差触发瞬缩: `{line.strip()}`",
                    )

    if len(report.errors) == before:
        report.mark_pass(2, "camera_rig.gd 已移除 punch_zoom 投影放大与 abs(a.y - b.y) 镜头瞬缩")


# ============================================================================
# 指标 3：若存在 metrics/scale.csv，核查完整轮廓 height_with_hair_horns 同形态动作间波动 <= 5%
# ============================================================================
def check_rule_3_scale_csv(root: Path, custom_csv: Optional[Path], report: AuditReport) -> None:
    before = len(report.errors)
    if custom_csv is not None:
        csv_path = custom_csv
        if not csv_path.is_file():
            report.fail(3, "scale.csv", f"显式指定的 CSV 文件不存在: {csv_path}")
            return
    else:
        csv_path = root / "metrics" / "scale.csv"
        if not csv_path.is_file():
            report.mark_pass(3, "未发现 metrics/scale.csv（按规范跳过可选实测表核查）")
            return

    text = _read_text(csv_path, 3, str(csv_path), report)
    if text is None:
        return

    reader = csv.DictReader(text.splitlines())
    fieldnames = reader.fieldnames or []
    required_cols = ("profile", "pose", "height_with_hair_horns")
    missing_cols = [c for c in required_cols if c not in fieldnames]
    if missing_cols:
        report.fail(
            3,
            str(csv_path),
            f"缺少必需列 {missing_cols}（必须直接核查完整轮廓 `height_with_hair_horns`，严禁删除或改名蒙混）",
        )
        return

    has_camera = "camera" in fieldnames
    has_stage = "stage" in fieldnames
    has_zoom = "zoom" in fieldnames
    has_hornless = "height_without_horn" in fieldnames

    # 按 (stage, profile, camera) 分组核查同形态不同动作完整轮廓高度；同时按 profile 核查去 zoom 归一化轮廓高度
    grouped: Dict[Tuple[str, ...], List[Tuple[int, str, float]]] = {}
    normalized_by_profile: Dict[str, List[Tuple[int, str, str, float]]] = {}
    row_count = 0

    for row_idx, row in enumerate(reader, start=2):
        profile = (row.get("profile") or "").strip()
        pose = (row.get("pose") or "").strip()
        raw_full_h = (row.get("height_with_hair_horns") or "").strip()
        if not profile and not pose and not raw_full_h:
            continue
        row_count += 1
        try:
            full_h = float(raw_full_h)
        except ValueError:
            report.fail(3, f"{csv_path.name}:L{row_idx}", f"非法 height_with_hair_horns 数值: `{raw_full_h}`")
            continue

        if not math.isfinite(full_h) or full_h <= 0.0:
            report.fail(3, f"{csv_path.name}:L{row_idx}", f"height_with_hair_horns 必须为正数，实测 `{full_h}`")
            continue

        if has_hornless:
            raw_no_horn = (row.get("height_without_horn") or "").strip()
            if raw_no_horn != "":
                try:
                    no_horn_h = float(raw_no_horn)
                    if full_h + 0.05 < no_horn_h:
                        report.fail(
                            3,
                            f"{csv_path.name}:L{row_idx} ({profile}/{pose})",
                            f"反作弊异常：完整轮廓 height_with_hair_horns ({full_h:.2f}) 小于 height_without_horn ({no_horn_h:.2f})",
                        )
                except ValueError:
                    pass

        stage_key = (row.get("stage") or "0").strip() if has_stage else "0"
        cam_key = (row.get("camera") or "default").strip() if has_camera else "default"
        group_key = (stage_key, profile, cam_key)
        grouped.setdefault(group_key, []).append((row_idx, pose, full_h))

        if has_zoom:
            raw_zoom = (row.get("zoom") or "").strip()
            try:
                z = float(raw_zoom)
                if math.isfinite(z) and z > 0.0:
                    normalized_by_profile.setdefault(profile, []).append((row_idx, f"{pose}@cam{cam_key}", cam_key, full_h / z))
            except ValueError:
                pass

    if row_count == 0:
        report.fail(3, str(csv_path), "scale.csv 为空表，无有效采样行")
        return

    for (stage_key, profile, cam_key), samples in sorted(grouped.items()):
        distinct_poses = {pose for _, pose, _ in samples}
        if len(distinct_poses) < 2:
            report.warn(3, f"{csv_path.name} [{profile} cam={cam_key}]", f"仅采样到 {len(distinct_poses)} 个动作，建议覆盖站立/走/砍1等多动作")
            continue
        min_row, min_pose, min_h = min(samples, key=lambda item: item[2])
        max_row, max_pose, max_h = max(samples, key=lambda item: item[2])
        drift = (max_h - min_h) / min_h
        if drift > MAX_SILHOUETTE_DRIFT + 1e-9:
            report.fail(
                3,
                f"{csv_path.name} [stage={stage_key}, profile={profile}, camera={cam_key}]",
                f"完整轮廓 height_with_hair_horns 动作间波动 +{drift * 100.0:.2f}% 超出 5.00% 上限 "
                f"(最小: L{min_row} `{min_pose}`={min_h:.2f}, 最大: L{max_row} `{max_pose}`={max_h:.2f})",
            )

    # 若同一形态跨机位去 zoom 后仍存在跨动作超标波动，同样拦截
    if len(report.errors) == before and normalized_by_profile:
        for profile, norm_samples in sorted(normalized_by_profile.items()):
            if len(norm_samples) < 2:
                continue
            min_row, min_label, _, min_nh = min(norm_samples, key=lambda item: item[3])
            max_row, max_label, _, max_nh = max(norm_samples, key=lambda item: item[3])
            drift = (max_nh - min_nh) / min_nh
            if drift > MAX_SILHOUETTE_DRIFT + 1e-9:
                report.fail(
                    3,
                    f"{csv_path.name} [profile={profile} 归一化轮廓]",
                    f"height_with_hair_horns / zoom 波动 +{drift * 100.0:.2f}% 超出 5.00% 上限 "
                    f"(最小: L{min_row} `{min_label}`={min_nh:.2f}, 最大: L{max_row} `{max_label}`={max_nh:.2f})",
                )

    if len(report.errors) == before:
        report.mark_pass(3, f"{csv_path.name} 全部形态完整轮廓 height_with_hair_horns 动作波动均 <= 5%")


# ============================================================================
# 指标 4：lg_berserk_ticks == 480、lg3 damage_multiplier >= 1.28、damage_taken_multiplier <= 0.70
# ============================================================================
def check_rule_4_lg3_balance(
    v5_combat: Optional[Dict[str, Any]],
    profiles: Optional[Dict[str, Any]],
    report: AuditReport,
) -> None:
    before = len(report.errors)
    if not isinstance(v5_combat, dict) or not isinstance(profiles, dict):
        return

    berserk_ticks = v5_combat.get("lg_berserk_ticks")
    if not _is_num(berserk_ticks) or not math.isclose(float(berserk_ticks), 480.0, abs_tol=1e-6):
        report.fail(
            4,
            "v5-combat.json :: lg_berserk_ticks",
            f"期望 == 480（8秒三气归来），当前值为 `{berserk_ticks}`",
        )

    lg3 = profiles.get("lg3")
    if not isinstance(lg3, dict):
        report.fail(4, "combat-profiles.json :: lg3", "缺失 `lg3` 形态配置")
        return

    dmg_mul, dmg_loc = _find_profile_metric(lg3, "damage_multiplier")
    if not _is_num(dmg_mul) or float(dmg_mul) + 1e-9 < 1.28:
        report.fail(
            4,
            f"combat-profiles.json :: lg3.{dmg_loc}",
            f"期望 damage_multiplier >= 1.28，当前值为 `{dmg_mul}`",
        )

    taken_mul, taken_loc = _find_profile_metric(lg3, "damage_taken_multiplier")
    if not _is_num(taken_mul) or float(taken_mul) <= 0.0 or float(taken_mul) - 1e-9 > 0.70:
        report.fail(
            4,
            f"combat-profiles.json :: lg3.{taken_loc}",
            f"期望 0 < damage_taken_multiplier <= 0.70（至少 30% 免伤），当前值为 `{taken_mul}`",
        )

    if len(report.errors) == before:
        report.mark_pass(
            4,
            f"龙公三气归来达标 (lg_berserk_ticks=480, lg3 dmg={float(dmg_mul):.2f}x, taken={float(taken_mul):.2f}x)",
        )


# ============================================================================
# 指标 5：fy2 revive_hp == 0.50、damage_multiplier >= 1.30、damage_taken_multiplier >= 1.25，
#         且 fighter.gd 中已无 factor *= 0.65 的错误减伤
# ============================================================================
def check_rule_5_fy2_glass_cannon(
    profiles: Optional[Dict[str, Any]],
    fighter_path: Optional[Path],
    fighter_raw: Optional[str],
    report: AuditReport,
) -> None:
    before = len(report.errors)
    if isinstance(profiles, dict):
        fy2 = profiles.get("fy2")
        if not isinstance(fy2, dict):
            report.fail(5, "combat-profiles.json :: fy2", "缺失 `fy2` 形态配置")
        else:
            revive_hp, rev_loc = _find_profile_metric(fy2, "revive_hp")
            if not _is_num(revive_hp) or not math.isclose(float(revive_hp), 0.50, abs_tol=1e-6):
                report.fail(
                    5,
                    f"combat-profiles.json :: fy2.{rev_loc}",
                    f"期望 revive_hp == 0.50，当前值为 `{revive_hp}`",
                )

            # 同步校验一阶段 fy 的 revive_hp（防止 fighter.gd revive() 从切换前 fy.transform_rule 读取被篡改的值）
            fy = profiles.get("fy")
            if isinstance(fy, dict):
                fy_rev, fy_rev_loc = _find_profile_metric(fy, "revive_hp")
                if fy_rev is not None and (not _is_num(fy_rev) or not math.isclose(float(fy_rev), 0.50, abs_tol=1e-6)):
                    report.fail(
                        5,
                        f"combat-profiles.json :: fy.{fy_rev_loc}",
                        f"fy 阶段切换源 revive_hp 亦须保持 == 0.50，当前值为 `{fy_rev}`",
                    )

            dmg_mul, dmg_loc = _find_profile_metric(fy2, "damage_multiplier")
            if not _is_num(dmg_mul) or float(dmg_mul) + 1e-9 < 1.30:
                report.fail(
                    5,
                    f"combat-profiles.json :: fy2.{dmg_loc}",
                    f"期望 damage_multiplier >= 1.30，当前值为 `{dmg_mul}`",
                )

            taken_mul, taken_loc = _find_profile_metric(fy2, "damage_taken_multiplier")
            if not _is_num(taken_mul) or float(taken_mul) + 1e-9 < 1.25:
                report.fail(
                    5,
                    f"combat-profiles.json :: fy2.{taken_loc}",
                    f"期望 damage_taken_multiplier >= 1.25，当前值为 `{taken_mul}`",
                )

    if fighter_raw is not None:
        code = _strip_gd_comments(fighter_raw)
        bad_factor_re = re.compile(r"\bfactor\s*(?:\*=\s*0\.65|=\s*factor\s*\*\s*0\.65)\b")
        fy_timer_dr_re = re.compile(r"\bfy_phase2_timer\s*>\s*0[^\n]*\bfactor\s*\*=\s*0\.\d+")
        fname = fighter_path.name if fighter_path else "fighter.gd"
        for lineno, line in enumerate(code.splitlines(), start=1):
            if bad_factor_re.search(line) or fy_timer_dr_re.search(line):
                report.fail(
                    5,
                    f"{fname}:{lineno}",
                    f"仍残留 `factor *= 0.65`（或 fy_phase2_timer 错误减伤）逻辑: `{line.strip()}`",
                )

    if len(report.errors) == before and isinstance(profiles, dict) and fighter_raw is not None:
        report.mark_pass(5, "fy2 半血玻璃大炮参数达标且 fighter.gd 已彻底移除 factor *= 0.65 错误减伤")


# ============================================================================
# 指标 6：dash >= 300、landing_recovery_ticks == 0、normal_chain_buffer_ticks >= 4
# ============================================================================
def check_rule_6_movement_and_buffer(
    v5_combat: Optional[Dict[str, Any]],
    fighter_raw: Optional[str],
    report: AuditReport,
) -> None:
    before = len(report.errors)
    if not isinstance(v5_combat, dict):
        return

    dash_val = v5_combat.get("dash")
    if not _is_num(dash_val) or float(dash_val) + 1e-9 < 300.0:
        report.fail(
            6,
            "v5-combat.json :: dash",
            f"期望 dash >= 300，当前值为 `{dash_val}`",
        )

    land_rec = v5_combat.get("landing_recovery_ticks")
    if not _is_num(land_rec) or not math.isclose(float(land_rec), 0.0, abs_tol=1e-6):
        report.fail(
            6,
            "v5-combat.json :: landing_recovery_ticks",
            f"期望 landing_recovery_ticks == 0（落地零僵直），当前值为 `{land_rec}`",
        )

    buf_ticks = v5_combat.get("normal_chain_buffer_ticks")
    if buf_ticks is None and fighter_raw is not None:
        # 兼容极少数将 normal_chain_buffer_ticks 定义在 fighter.gd 常量中的实现，但优先要求配置化
        code = _strip_gd_comments(fighter_raw)
        m = re.search(r"\bnormal_chain_buffer_ticks\b\s*(?::=\s*|=\s*|,\s*)(\d+)", code)
        if m:
            buf_ticks = int(m.group(1))

    if not _is_num(buf_ticks) or float(buf_ticks) + 1e-9 < 4.0:
        report.fail(
            6,
            "v5-combat.json :: normal_chain_buffer_ticks",
            f"期望 normal_chain_buffer_ticks >= 4，当前值为 `{buf_ticks}`",
        )

    if len(report.errors) == before:
        report.mark_pass(
            6,
            f"机动与缓冲达标 (dash={dash_val}, landing_recovery_ticks={land_rec}, normal_chain_buffer_ticks={buf_ticks})",
        )


# ============================================================================
# 指标 7：砍1..砍4 的 step <= 2.2
# ============================================================================
def check_rule_7_normal_steps(
    root: Path,
    profiles: Optional[Dict[str, Any]],
    fighter_raw: Optional[str],
    report: AuditReport,
) -> None:
    before = len(report.errors)
    if not isinstance(profiles, dict):
        return

    # 1) 解析 fighter.gd 中 move.get("step", default) 的兜底步进值
    fallback_step: float = 5.0
    if fighter_raw is not None:
        code = _strip_gd_comments(fighter_raw)
        m = re.search(r"""move\.get\s*\(\s*['"]step['"]\s*,\s*([-+]?\d+(?:\.\d+)?)\s*\)""", code)
        if m:
            fallback_step = float(m.group(1))

    # 2) 若仓库存在 data/moves.json，读取底层英雄基础动作表
    moves_path = _find_first_existing(root, ("data/moves.json", "data/config/moves.json"))
    heroes_moves: List[Dict[str, Any]] = []
    if moves_path is not None:
        try:
            raw_moves = json.loads(moves_path.read_text(encoding="utf-8-sig"))
            if isinstance(raw_moves, dict) and isinstance(raw_moves.get("heroes"), list):
                heroes_moves = [h for h in raw_moves["heroes"] if isinstance(h, dict)]
        except Exception as exc:
            report.fail(7, str(moves_path), f"读取基础动作表失败: {exc}")

    # 3) 对全部形态逐一解析 砍1..砍4 的真实生效 step（profile.moves -> moves.json -> fighter.gd fallback）
    for pid, pdata in profiles.items():
        if not isinstance(pdata, dict):
            continue
        pmoves = pdata.get("moves")
        if not isinstance(pmoves, dict):
            report.fail(7, f"combat-profiles.json :: {pid}", "缺失 moves 字典")
            continue

        base_id = str(pdata.get("base_id", pid))
        hero_idx = 0 if base_id == "fy" or pid.startswith("fy") else (1 if base_id == "lg" or pid.startswith("lg") else -1)
        base_hero_dict = heroes_moves[hero_idx] if (0 <= hero_idx < len(heroes_moves)) else {}

        for slot in NORMAL_STEP_SLOTS:
            slot_entry = pmoves.get(slot)
            if not isinstance(slot_entry, dict):
                report.fail(7, f"combat-profiles.json :: {pid}.moves.{slot}", f"缺失 `{slot}` 招式定义")
                continue

            step_source = f"{pid}.moves.{slot}.step"
            if "step" in slot_entry:
                eff_step = slot_entry["step"]
            elif isinstance(base_hero_dict.get(slot), dict) and "step" in base_hero_dict[slot]:
                eff_step = base_hero_dict[slot]["step"]
                step_source = f"{pid}.moves.{slot} (继承自 moves.json)"
            else:
                eff_step = fallback_step
                step_source = f"{pid}.moves.{slot} (未显式配置 step，回退至 fighter.gd 默认值 {fallback_step})"

            if not _is_num(eff_step) or float(eff_step) > MAX_NORMAL_STEP + 1e-9:
                report.fail(
                    7,
                    f"combat-profiles.json :: {step_source}",
                    f"期望 step <= {MAX_NORMAL_STEP}，实际生效值为 `{eff_step}`",
                )

    if len(report.errors) == before:
        report.mark_pass(7, f"全部角色形态 砍1..砍4 实际生效 step 均 <= {MAX_NORMAL_STEP}")


# ============================================================================
# 指标 8：校验 fighter_ai.gd 不含非确定性函数调用
# ============================================================================
def check_rule_8_fighter_ai_determinism(root: Path, report: AuditReport) -> None:
    before = len(report.errors)
    ai_path = root / "scripts" / "battle" / "fighter_ai.gd"
    raw = _read_text(ai_path, 8, "scripts/battle/fighter_ai.gd", report)
    if raw is None:
        return

    masked = _mask_gd_strings_and_comments(raw)
    code = _strip_gd_comments(raw)

    # 1) 接口契约存在性校验
    if not re.search(r"^\s*func\s+reset\s*\(", code, flags=re.MULTILINE):
        report.fail(8, "fighter_ai.gd", "缺失 `func reset()` 接口签名")
    if not re.search(r"^\s*func\s+decide\s*\(", code, flags=re.MULTILINE):
        report.fail(8, "fighter_ai.gd", "缺失 `func decide(state)` 接口签名")
    if "rng_roll" not in raw:
        report.fail(8, "fighter_ai.gd", "未使用确定性随机输入 `state[\"rng_roll\"]`")

    # 2) 非确定性 API / 全局时钟 / 随机源静态扫描
    forbidden_patterns: Sequence[Tuple[str, re.Pattern[str]]] = (
        ("randf 系列随机函数", re.compile(r"\brandf(?:_range|n)?\b")),
        ("randi 系列随机函数", re.compile(r"\brandi(?:_range)?\b")),
        ("rand_from_seed / randomize / seed", re.compile(r"\b(?:rand_from_seed|randomize|seed)\s*\(")),
        ("RandomNumberGenerator 实例", re.compile(r"\bRandomNumberGenerator\b")),
        ("Array.pick_random / shuffle", re.compile(r"\.\s*(?:pick_random|shuffle)\s*\(")),
        ("Time 系统时钟调用", re.compile(r"\bTime\b")),
        ("OS 系统时钟/环境调用", re.compile(r"\bOS\s*\.\s*(?:get_ticks|get_unix_time|get_time|get_datetime|get_process_id)")),
        ("Engine 渲染帧计数非确定性调用", re.compile(r"\bEngine\s*\.\s*get_(?:frames_drawn|frames_per_second|process_frames)\s*\(")),
        ("Object.get_instance_id 内存地址相关调用", re.compile(r"\.\s*get_instance_id\s*\(")),
    )

    for lineno, line in enumerate(masked.splitlines(), start=1):
        for desc, pat in forbidden_patterns:
            if pat.search(line):
                orig_line = code.splitlines()[lineno - 1].strip()
                report.fail(
                    8,
                    f"fighter_ai.gd:{lineno}",
                    f"严禁非确定性调用 [{desc}]: `{orig_line}`",
                )

    # 兼容 test_fighter_ai.gd 源码全文子串强校验（防止注释中残留敏感词导致测试套件误判）
    for strict_token in ("randf", "randi", "randomize", "Time"):
        if strict_token in raw and len(report.errors) == before:
            report.fail(
                8,
                "fighter_ai.gd",
                f"源码（含注释/字符串）中存在禁用标识符 `{strict_token}`，请彻底移除",
            )

    if len(report.errors) == before:
        report.mark_pass(8, "fighter_ai.gd 接口签名完整且通过纯确定性零污染校验")


def run_audit(root: Path, custom_scale_csv: Optional[Path] = None) -> AuditReport:
    report = AuditReport()

    fighter_path = _find_first_existing(
        root,
        ("fighter.gd", "scripts/battle/fighter.gd", "scripts/fighter.gd"),
    )
    if fighter_path is None:
        report.fail(5, "fighter.gd", f"在 {root} 下未找到 fighter.gd（已搜索根目录与 scripts/battle/）")
        fighter_raw = None
    else:
        fighter_raw = _read_text(fighter_path, 5, str(fighter_path.relative_to(root)), report)

    v5_combat_path = _find_first_existing(
        root,
        ("data/v5-combat.json", "v5-combat.json", "data/config/v5-combat.json"),
    )
    v5_combat_raw = _read_json(v5_combat_path, 6, "data/v5-combat.json", report)
    v5_combat = v5_combat_raw if isinstance(v5_combat_raw, dict) else None
    if v5_combat_raw is not None and v5_combat is None:
        report.fail(6, "v5-combat.json", "顶层结构必须为 JSON Object")

    profiles_path = root / "data" / "config" / "combat-profiles.json"
    profiles_raw = _read_json(profiles_path, 4, "data/config/combat-profiles.json", report)
    profiles = profiles_raw if isinstance(profiles_raw, dict) else None
    if profiles_raw is not None and profiles is None:
        report.fail(4, "data/config/combat-profiles.json", "顶层结构必须为 JSON Object")

    check_rule_1_pose_resolver(root, report)
    check_rule_2_camera_rig(root, report)
    check_rule_3_scale_csv(root, custom_scale_csv, report)
    check_rule_4_lg3_balance(v5_combat, profiles, report)
    check_rule_5_fy2_glass_cannon(profiles, fighter_path, fighter_raw, report)
    check_rule_6_movement_and_buffer(v5_combat, fighter_raw, report)
    check_rule_7_normal_steps(root, profiles, fighter_raw, report)
    check_rule_8_fighter_ai_determinism(root, report)

    return report


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="《宿命决战·王庭之战（fate-v5）》Stage 4D 手感与体型防作弊总质检器"
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=None,
        help="项目根目录路径（默认自动定位脚本上级目录或当前工作目录）",
    )
    parser.add_argument(
        "--scale-csv",
        type=Path,
        default=None,
        help="可选：显式指定待核查的 scale.csv 路径（默认自动检查 <root>/metrics/scale.csv）",
    )
    args = parser.parse_args(argv)

    root = args.root.resolve() if args.root is not None else _resolve_default_root()
    scale_csv = args.scale_csv.resolve() if args.scale_csv is not None else None

    print(f"=== fate-v5 Stage 4D 防作弊总质检开始 (root={root}) ===")
    report = run_audit(root, scale_csv)

    for msg in report.passed_checks:
        print(msg)
    for warn in report.warnings:
        print(warn)
    for err in report.errors:
        print(err, file=sys.stderr)

    if not report.ok:
        print(
            f"\n[AUDIT FAILED] 共检出 {len(report.errors)} 项硬指标违规，请修复后重新运行质检！",
            file=sys.stderr,
        )
        return 1

    print(f"\n[AUDIT PASSED] 全部 {len(report.passed_checks)} 项硬指标核查通过！")
    return 0


if __name__ == "__main__":
    sys.exit(main())
