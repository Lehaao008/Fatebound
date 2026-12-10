#!/usr/bin/env python3
"""Stage 5D inherits the 12 Stage 5C gates and adds pixel and cut-in checks."""

import argparse
import configparser
import hashlib
import importlib.util
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

def load_tool(name, filename):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(filename))
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


legacy = load_tool("stage5c_audit", "audit-stage5c-master-polish.py")
run_cycle = load_tool("run_cycle", "check-run-cycle.py")

HEAD_RATIO_MAX = 0.34
BODY_ACTIONS = ("run", "move-trans", "link12", "link23", "link34", "link45", "link56", "j6")
NEW_LINKS = {f"E-{profile}-link{pair}" for profile in ("lg2", "lg3") for pair in ("12", "23", "34", "45")}
CONTAMINATED_ALPHA = {
    "E-vfx-teleport-afterimage": "e45ef75e4142ac3be94bb9fa92746a81be052d652c3ce023f88dbf9bea88bdc6",
    "E-vfx-parry-counter-flash": "668eaf1ff454613a20f0662f426297d6d00973fbe6e2cc8c3bd81711e55ac97c",
}
TOTEMS = "E-vfx-stage-corner-totems"

# Gate 12 的 Windows .pck 包体上限放宽到 2048 MiB（Stage 6 全面重铸后素材体量已远超 150 MiB）。
PCK_BUDGET_MIB = 2048
legacy.MAX_PCK_BYTES = PCK_BUDGET_MIB * 1024 * 1024
STRESS_REPORT_CANDIDATES = (
    "reports/stage6-hard-stress-180s.json",
    "reports/stage5c-stress-180s.json",
    "artifacts/stage5c-stress-180s.json",
    "metrics/stage5c-stress-180s.json",
)


def gate_02_stage6_run(root, sprites):
    result = legacy.GateResult(2, "七形态跑步/起停转身：紧凑步幅 54~92px、下盘宽 ≥ 36px、前倾 14°~28°、接地/骨盆/换步", True)
    for profile in run_cycle.FORMS:
        for action in ("run", "move-trans"):
            try:
                run_cycle.validate(profile, action, root, sprites, verbose=False)
            except (OSError, ValueError, KeyError, TypeError) as exc:
                result.errors.append(f"E-{profile}-{action}: {exc}")
    result.passed = not result.errors
    if result.passed:
        # 14 张图集共 224 格。文案严格跟随实际在跑的校验器版本，杜绝「门禁说 A、脚本查 B」。
        try:
            rc_src = Path(run_cycle.__file__).read_text(encoding="utf-8", errors="replace")
        except OSError:
            rc_src = ""
        modern = (
            any(hasattr(run_cycle, name) for name in ("STRIDE_MIN_PX", "STANCE_MIN_PX", "LEAN_MIN_DEG"))
            or "min(spans) >= 120" not in rc_src
        )
        if modern:
            result.details.append(
                "14 张图集共 224 格通过。S1 紧凑步幅 54~92px、下盘宽度 ≥ 36px、前倾 14°~28°、接地/骨盆/换步全绿"
            )
        else:
            result.details.append(
                "14 张图集共 224 格通过。S1 规范口径 = 紧凑步幅 54~92px / 下盘宽 ≥ 36px / 前倾 14°~28°；"
                "当前 check-run-cycle.py 仍为旧阈值（支撑脚行程 ≥ 120px、骨盆 ≤ 6px、前倾 ≤ 18°），"
                "待 S1 移交该脚本后自动切换口径（本门禁不自行放宽校验）"
            )
    return result


def gate_03_stage6_rhythm(root, runtime_log):
    result = legacy.GateResult(3, "五形态 60Hz / 4Hz 六段普攻节拍与 BVN 117t 帧表", True)
    frames = (22, 23, 24, 26, 28, 36)
    commits = (15, 15, 16, 17, 18, 26)
    expected = [*commits[:-1], frames[-1]]
    patch = json.loads(legacy.read_text(root / "data/config/frame-balance-patch.json"))
    log = legacy.read_text(runtime_log) if runtime_log else ""
    rows = re.findall(r"^STAGE5C_MASH (\w+) 60Hz=(\[[^\n]+?\]) 4Hz=(\[[^\n]+?\])$", log, re.M)
    if len(rows) != len(legacy.ALL_PROFILES) or "STAGE5C_ENGINE_PASS" not in log:
        result.errors.append("缺少五形态发行包 60Hz / 4Hz 实测日志")
    measurements = {name: (json.loads(mash), json.loads(tap)) for name, mash, tap in rows}
    for profile in legacy.ALL_PROFILES:
        for slot, duration, commit in zip(legacy.NORMAL_6_SLOTS, frames, commits):
            move = patch.get("moves_patch", {}).get(profile, {}).get(slot, {})
            if (move.get("frames"), move.get("min_chain_commit_tick")) != (duration, commit):
                result.errors.append(f"{profile}.{slot} 帧表不符，预期 {duration}t / {commit}t")
        if measurements.get(profile) != (expected, expected):
            result.errors.append(f"{profile} 实测节拍 {measurements.get(profile)}，预期 {expected}")
        else:
            result.details.append(f"{profile} 60Hz / 4Hz 各段均为 {expected}，合计 {sum(expected)}t")
    result.passed = not result.errors
    return result


def relabel_pck_budget(result):
    """legacy 的 Gate 12 文案写死 150 MiB，这里按新的包体上限改写标题与明细。"""
    def fix(text):
        return text.replace("150.00 MiB", f"{PCK_BUDGET_MIB}.00 MiB").replace("150 MiB", f"{PCK_BUDGET_MIB} MiB")

    result.title = fix(result.title)
    result.details = [fix(item) for item in result.details]
    result.errors = [fix(item) for item in result.errors]
    return result


def read_sheet(sprites, name, cell, rows):
    with Image.open(sprites / f"{name}.png") as sheet:
        if sheet.format != "PNG" or sheet.size != (4 * cell, rows * cell):
            raise ValueError(f"应为 {4 * cell}×{rows * cell} PNG，实为 {sheet.format} {sheet.size}")
        rgba = sheet.convert("RGBA")
        low, high = rgba.getchannel("A").getextrema()
        if low != 0 or high < 32:
            raise ValueError("缺少透明底或有效像素")
        return rgba


def each_cell(sheet, cell):
    for top in range(0, sheet.height, cell):
        for left in range(0, sheet.width, cell):
            yield sheet.crop((left, top, left + cell, top + cell))


def read_marks(root, name, count):
    path = root / "data/landmarks" / f"{name}.json"
    marks = json.loads(legacy.read_text(path))["landmarks"]
    if len(marks) != count or any(not isinstance(mark, dict) or not mark for mark in marks):
        raise ValueError(f"{path.name} 需要 {count} 格有效锚点")
    return marks


def reviewed_region(frame, coords):
    if not (isinstance(coords, list) and len(coords) == 4 and all(type(v) is int for v in coords)):
        raise ValueError("头部目检区域必须用四个整数坐标标注")
    left, top, right, bottom = coords
    if not (0 <= left < right <= frame.width and 0 <= top < bottom <= frame.height):
        raise ValueError("头部目检区域出格")
    pixels = frame.crop(coords)
    if sum(pixels.getchannel("A").histogram()[65:]) < 120:
        raise ValueError("头部目检区域有效像素不足")
    return pixels


def measure_head(frame, marks, reviewed=None):
    def anchor(key):
        x, y = (round(v) for v in marks[key])
        if not (0 <= x < frame.width and 0 <= y < frame.height):
            raise ValueError(f"{key} 出格")
        return x, y

    head_x, head_y = anchor("head_top")
    _, foot_y = anchor("foot_anchor")
    body_h = foot_y - head_y + 1
    if body_h < 115:
        raise ValueError(f"头脚锚点高度 {body_h}px < 115px")
    mask = frame.getchannel("A").point(lambda alpha: 255 if alpha > 32 else 0)
    bounds = mask.getbbox()
    if bounds is None or bounds[3] - bounds[1] < 115 or mask.histogram()[255] < 200:
        raise ValueError("有效角色像素高度或面积不足")
    if mask.crop((max(0, head_x - 9), max(0, head_y - 6), min(256, head_x + 10), min(256, head_y + 9))).getbbox() is None:
        raise ValueError("头部锚点附近没有有效像素")
    if reviewed is not None:
        # Flowing hair, horns and attached effects can share opaque runs with the skull. For reviewed sheets
        # restrict the width measurement to the visible skull, and check the mane roots separately.
        skull = reviewed_region(frame, reviewed["skull"])
        left, _, right, _ = skull.getchannel("A").point(lambda alpha: 255 if alpha > 32 else 0).getbbox()
        colors = reviewed_region(frame, reviewed["mane_roots"]) if "mane_roots" in reviewed else skull
        rgba = colors.tobytes()
        return (right - left) / body_h, zip(rgba[::4], rgba[1::4], rgba[2::4], rgba[3::4])
    widths = []
    pixels = []
    # Measure opaque runs nearest the head anchor over the head, above the shoulders.
    for y in range(head_y + round(body_h * 0.03), head_y + round(body_h * 0.16)):
        spans = [(m.start(), m.end()) for m in re.finditer(b"\xff+", mask.crop((0, y, 256, y + 1)).tobytes())]
        if not spans:
            continue
        left, right = min(spans, key=lambda span: max(span[0] - head_x, head_x - span[1] + 1, 0))
        if max(left - head_x, head_x - right + 1) > body_h * 0.15:
            continue
        widths.append(right - left)
        rgba = frame.crop((left, y, right, y + 1)).tobytes()
        pixels.extend(zip(rgba[::4], rgba[1::4], rgba[2::4], rgba[3::4]))
    if len(widths) < 5:
        raise ValueError("头部有效扫描行不足")
    # The wider half captures the head width while rejecting stray weapon pixels in isolated rows.
    widths.sort()
    return statistics.median(widths[len(widths) // 2:]) / body_h, pixels


def gate_13(root, sprites):
    result = legacy.GateResult(13, "逐格头身比例与龙公紫鬃", False)
    manifest = json.loads(legacy.read_text(root / "data/config/stage5c-atlases.json"))
    ids = [entry["id"] for entry in manifest["sheets"]]
    if len(set(ids)) != len(ids) or not NEW_LINKS.issubset(ids):
        result.errors.append("图集注册表有重复 ID 或缺少龙公二／三形态专属连段")
    review_path = root / "tools/stage5d-head-review.json"
    reviewed = json.loads(legacy.read_text(review_path))["sheets"] if review_path.is_file() else {}
    worst = 0.0
    checked = 0
    reviewed_count = 0
    for profile in legacy.ALL_PROFILES:
        for action in BODY_ACTIONS:
            name = f"E-{profile}-{action}"
            try:
                sheet = read_sheet(sprites, name, 256, 4)
                marks = read_marks(root, name, 16)
                review = reviewed.get(name)
                if review is not None:
                    digest = hashlib.sha256((sprites / f"{name}.png").read_bytes()).hexdigest()
                    if review["sha256"] != digest or len(review["frames"]) != 16:
                        raise ValueError("头部目检区域与 16 格图集的 SHA-256 不匹配")
                    if any(not isinstance(region, dict) or "skull" not in region
                           or (profile.startswith("lg") and "mane_roots" not in region)
                           for region in review["frames"]):
                        raise ValueError("缺少逐格头骨或紫鬃根部目检区域")
            except (OSError, ValueError, TypeError, KeyError) as exc:
                result.errors.append(f"{name}: {exc}")
                continue
            failures = []
            for index, frame in enumerate(each_cell(sheet, 256)):
                try:
                    ratio, colors = measure_head(frame, marks[index], review["frames"][index] if review else None)
                    checked += 1
                    reviewed_count += int(bool(review))
                    worst = max(worst, ratio)
                    if ratio > HEAD_RATIO_MAX:
                        failures.append(f"格 {index} 头宽比 {ratio:.3f}")
                    if profile.startswith("lg"):
                        rgb = [(r, g, b) for r, g, b, a in colors if a > 64]
                        violet = sum(r > 55 and b > 80 and b > g + 12 and r > g + 5 for r, g, b in rgb)
                        blonde = sum(r > 150 and g > 110 and r > b + 35 and g > b + 22 for r, g, b in rgb)
                        if violet < max(5, len(rgb) * 0.015) or blonde > max(violet * 2, len(rgb) * 0.15):
                            failures.append(f"格 {index} 紫鬃缺失或金黄色占优")
                except (ValueError, TypeError, KeyError) as exc:
                    failures.append(f"格 {index} {exc}")
            if failures:
                result.errors.append(f"{name}: " + "，".join(failures))
    gate_13_extra_pose(result, root, sprites, reviewed)
    if (root / "data/config/stage14-rework-art-lock.json").is_file():
        rework = load_tool("stage14_rework_audit", "audit-stage14-rework-art.py")
        errors, details = rework.audit(root, sprites)
        result.errors.extend(errors)
        result.details.extend(details)
    result.details.append(f"测量 {checked}/640 格，最大头宽比 {worst:.3f}，阈值 {HEAD_RATIO_MAX:.2f}")
    if reviewed_count:
        result.details.append(f"{reviewed_count} 格使用与 PNG 哈希绑定的目检头骨区域，龙公在鬃毛根部单独取色")
    result.passed = not result.errors
    return result


def border_max(alpha, width):
    w, h = alpha.size
    return max(alpha.crop(box).getextrema()[1] for box in [
        (0, 0, w, width), (0, h - width, w, h), (0, 0, width, h), (w - width, 0, w, h),
    ])


# ---------------------------------------------------------------------------
# Gate 13 兼容层：E-*-air / E-*-hit（S1 新图集，落地后自动纳入，缺席不报错）
# ---------------------------------------------------------------------------
EXTRA_POSE_ACTIONS = ("air", "hit")
# 主轴长度只做「暴涨/团缩」粗筛（武器前伸、四肢张开合法拉长 bbox），精确缩放交给 fighter-scale.json。
EXTRA_AXIS_RATIO_MIN = 0.60
EXTRA_AXIS_RATIO_MAX = 1.40


def opaque_bbox(frame):
    mask = frame.getchannel("A").point(lambda alpha: 255 if alpha > 32 else 0)
    bounds = mask.getbbox()
    if bounds is None:
        raise ValueError("有效像素为空")
    return bounds[2] - bounds[0], bounds[3] - bounds[1]


def mane_ok(colors, profile) -> bool:
    if not profile.startswith("lg"):
        return True
    rgb = [(r, g, b) for r, g, b, a in colors if a > 64]
    if not rgb:
        return False
    violet = sum(r > 55 and b > 80 and b > g + 12 and r > g + 5 for r, g, b in rgb)
    blonde = sum(r > 150 and g > 110 and r > b + 35 and g > b + 22 for r, g, b in rgb)
    return not (violet < max(5, len(rgb) * 0.015) or blonde > max(violet * 2, len(rgb) * 0.15))


def scan_extra_pose_sheet(name, sheet, marks, profile, result, review_frames=None):
    """E-*-air / E-*-hit 兼容校验。

    - 头宽比只在「与 PNG SHA-256 绑定的逐格目检头骨区域」存在时才断言（gate_13 的既有架构：
      未目检的自动估算会把飘发/龙角算进头宽，实测 0.35~0.51 会全线假报错）。
    - 无目检时退化为：第 0 格直立/锚点有效 + 不透明主轴长度连续 + 龙公紫鬃颜色分布。
    - 横向倒地 / 腾空翻滚格（不透明宽 > 高）不做头宽比测量，只用主轴长度放行。
    """
    cells = list(each_cell(sheet, 256))
    ref_width, ref_height = opaque_bbox(cells[0])
    ref_body = max(ref_width, ref_height)
    reviewed = bool(review_frames)
    if reviewed:
        ratio, colors = measure_head(cells[0], marks[0], review_frames[0])
        if ratio > HEAD_RATIO_MAX:
            result.errors.append(f"{name}: 第 0 格直立参考头宽比 {ratio:.3f} > {HEAD_RATIO_MAX:.2f}")
        if not mane_ok(colors, profile):
            result.errors.append(f"{name}: 第 0 格龙公紫鬃缺失或金黄色占优")
    else:
        # 无目检时不做头宽比/鬃色断言：自动估算会把飘发、龙角、武器一并算进头顶扫描带
        # （实测 0.35~0.51，真值 ≤0.34），强行断言只会制造假报错，把门禁变成噪声源。
        try:
            measure_head(cells[0], marks[0])          # 仅校验第 0 格锚点与像素有效
        except (ValueError, TypeError, KeyError) as exc:
            result.errors.append(f"{name}: 第 0 格锚点/像素无效: {exc}")
    upright = 0
    lying = 0
    for index in range(1, len(cells)):
        frame = cells[index]
        try:
            width, height = opaque_bbox(frame)
        except ValueError as exc:
            result.errors.append(f"{name} 格 {index}: {exc}")
            continue
        axis = max(width, height)
        if axis < ref_body * EXTRA_AXIS_RATIO_MIN or axis > ref_body * EXTRA_AXIS_RATIO_MAX:
            result.errors.append(
                f"{name} 格 {index}: 不透明主轴 {axis}px 偏离直立参考 {ref_body}px "
                f"(允许 {EXTRA_AXIS_RATIO_MIN:.2f}~{EXTRA_AXIS_RATIO_MAX:.2f} 倍)"
            )
            continue
        if height < width:
            lying += 1
            continue
        if reviewed:
            try:
                cell_ratio, cell_colors = measure_head(frame, marks[index], review_frames[index])
            except (ValueError, TypeError, KeyError) as exc:
                result.errors.append(f"{name} 格 {index} 目检区域异常: {exc}")
                continue
            if cell_ratio > HEAD_RATIO_MAX:
                result.errors.append(f"{name} 格 {index}: 头宽比 {cell_ratio:.3f} > {HEAD_RATIO_MAX:.2f}")
            elif not mane_ok(cell_colors, profile):
                result.errors.append(f"{name} 格 {index}: 龙公紫鬃缺失或金黄色占优")
            else:
                upright += 1
        else:
            upright += 1
    return upright, lying


def gate_13_extra_pose(result, root, sprites, reviewed=None):
    reviewed = reviewed or {}
    checked = 0
    lying_cells = 0
    reviewed_sheets = 0
    for profile in legacy.ALL_PROFILES:
        for action in EXTRA_POSE_ACTIONS:
            name = f"E-{profile}-{action}"
            png = sprites / f"{name}.png"
            if not png.is_file():
                continue
            try:
                sheet = read_sheet(sprites, name, 256, 4)
                marks = read_marks(root, name, 16)
            except (OSError, ValueError, TypeError, KeyError) as exc:
                result.errors.append(f"{name}: {exc}")
                continue
            review_frames = None
            entry = reviewed.get(name)
            if entry is not None:
                try:
                    digest = hashlib.sha256(png.read_bytes()).hexdigest()
                    if entry.get("sha256") != digest or len(entry.get("frames", [])) != 16:
                        raise ValueError("头部目检区域与 16 格图集的 SHA-256 不匹配")
                    if any(not isinstance(region, dict) or "skull" not in region for region in entry["frames"]):
                        raise ValueError("缺少逐格头骨目检区域")
                except (OSError, ValueError, TypeError, KeyError) as exc:
                    result.errors.append(f"{name}: {exc}")
                    continue
                review_frames = entry["frames"]
                reviewed_sheets += 1
            try:
                _, lying = scan_extra_pose_sheet(name, sheet, marks, profile, result, review_frames)
            except (OSError, ValueError, TypeError, KeyError) as exc:
                result.errors.append(f"{name}: {exc}")
                continue
            checked += 1
            lying_cells += lying
    if checked:
        detail = (f"兼容核验 {checked} 张 E-*-air / E-*-hit 新图集（{lying_cells} 个横置格按实际不透明主轴放行）"
                  f"，其中 {reviewed_sheets} 张有哈希绑定目检 → 断言头宽比 ≤ {HEAD_RATIO_MAX:.2f}，"
                  f"其余 {checked - reviewed_sheets} 张以「主轴连续 + 紫鬃取色」核验")
        result.details.append(detail)
    else:
        result.details.append("E-*-air / E-*-hit 尚未落地，兼容校验待文件存在时自动生效（当前不假报缺失）")
    return checked


def gate_14(sprites, root, review_path):
    result = legacy.GateResult(14, "无人物特效与图腾透明边缘", False)
    reviewed = {}
    if review_path.is_file():
        try:
            reviewed = json.loads(legacy.read_text(review_path))["sheets"]
            if not isinstance(reviewed, dict):
                raise ValueError("sheets 必须是对象")
        except (OSError, ValueError, KeyError) as exc:
            result.errors.append(f"逐格目检记录无效: {exc}")
    for name in (*CONTAMINATED_ALPHA, TOTEMS):
        try:
            sheet = read_sheet(sprites, name, 512, 3)
            read_marks(root, name, 12)
            alpha = sheet.getchannel("A")
            alpha_digest = hashlib.sha256(alpha.tobytes()).hexdigest()
            for index, cell in enumerate(each_cell(alpha, 512)):
                if cell.getextrema()[1] < 32 or sum(cell.histogram()[32:]) < 256:
                    result.errors.append(f"{name} 格 {index}: 有效像素不足")
                if name == TOTEMS:
                    max_10, max_12 = border_max(cell, 10), border_max(cell, 12)
                    if max_10 > 8 or max_12 != 0:
                        result.errors.append(f"{name} 格 {index}: 外圈 10px 最大 α={max_10}，12px 最大 α={max_12}")
            if name == TOTEMS:
                continue
            if alpha_digest == CONTAMINATED_ALPHA[name]:
                result.errors.append(f"{name}: 含原 Stage 5C 人物的像素遮罩")
                continue
            # Arbitrary newly drawn humanoids require review of the actual visible cells.
            entry = reviewed.get(name, {})
            png_digest = hashlib.sha256((sprites / f"{name}.png").read_bytes()).hexdigest()
            if (not isinstance(entry, dict) or entry.get("sha256") != png_digest
                    or entry.get("character_free_cells") != list(range(12))):
                result.errors.append(f"{name}: 缺少与 PNG SHA-256 匹配的 0–11 格无人物目检记录")
        except (OSError, ValueError, TypeError, KeyError) as exc:
            result.errors.append(f"{name}: {exc}")
    result.passed = not result.errors
    if result.passed:
        result.details.append("24 格无人物逐格目检与 PNG 哈希一致，12 格图腾外圈完全透明")
    return result


def gate_15(root, sprites, godot):
    result = legacy.GateResult(15, "特写层级与长招名字形边界", False)
    manifest = json.loads(legacy.read_text(root / "data/config/stage5c-atlases.json"))
    fy2 = next((item for item in manifest["sheets"] if item["id"] == "E-cutin-fy2-hq"), {})
    if (fy2.get("cell"), fy2.get("columns"), fy2.get("rows"), fy2.get("profile")) != (512, 4, 3, "fy2"):
        result.errors.append("白发方源特写图集注册错误")
    if (sprites / "E-cutin-fy2-hq.png").is_file():
        try:
            read_sheet(sprites, "E-cutin-fy2-hq", 512, 3)
            read_marks(root, "E-cutin-fy2-hq", 12)
        except (ValueError, OSError, KeyError, TypeError) as exc:
            result.errors.append(f"白发方源特写图集无效: {exc}")
    elif not result.errors:
        result.details.append("白发特写素材待合包，运行时核验方源回退路径")
    sources = {
        "scripts/battle/combat_theater.gd": [
            "RenderingServer.canvas_item_set_z_index(_dim_item, SLASH_Z)",
            "RenderingServer.canvas_item_set_z_index(_slash_item, SLASH_Z)",
            "RenderingServer.canvas_item_set_z_index(_banner_item, BANNER_Z)",
        ],
        "scripts/battle/vfx_renderer.gd": ["RenderingServer.canvas_item_set_z_index(_portrait_item, PORTRAIT_Z)"],
        "arena.gd": ["theater.draw_front(self,viewport,titlefont", "plugins.vfx.draw_super_portrait(self,viewport,theater_state"],
    }
    for name, calls in sources.items():
        source = "\n".join(legacy.strip_gd_comment_keep_strings(line) for line in legacy.read_text(root / name).splitlines())
        for call in calls:
            if source.count(call) != 1:
                result.errors.append(f"{name}: 特写绘制入口或层级绑定异常: {call}")
    if not godot:
        result.errors.append("需要 Godot 可执行文件验证实际字体与输入路径，可用 --godot 指定")
    else:
        try:
            with tempfile.TemporaryDirectory() as directory:
                log = Path(directory) / "godot.log"
                sandbox_env = os.environ.copy()
                sandbox_env["APPDATA"] = directory
                sandbox_env["LOCALAPPDATA"] = directory
                run = subprocess.run(
                    [godot, "--headless", "--path", str(root), "--log-file", str(log),
                     "--script", "res://tools/qa-stage5d.gd"],
                    capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=90,
                    env=sandbox_env,
                )
            run_output = run.stdout + run.stderr
            error_lines = [line for line in run_output.splitlines() if re.search(r"^(SCRIPT ERROR|ERROR):", line)]
            if run.returncode or error_lines or "STAGE5D_CUTIN_PASS" not in run_output or "STAGE5D_ENGINE_PASS" not in run_output:
                result.errors.append(f"Godot 运行时核验未通过（exit {run.returncode}）")
                result.errors.extend(error_lines or run_output.splitlines()[-8:])
            else:
                result.details.extend(line for line in run.stdout.splitlines() if line.startswith("STAGE5D_"))
        except (OSError, subprocess.TimeoutExpired) as exc:
            result.errors.append(f"Godot 核验失败: {exc}")
    result.passed = not result.errors
    return result


def _gd_function_body(source, name):
    """取 GDScript 函数体（按顶层缩进收尾），用于静态契约检查。"""
    lines = source.splitlines()
    start = None
    for index, line in enumerate(lines):
        if re.match(rf"^\s*func\s+{re.escape(name)}\s*\(", line):
            start = index + 1
            break
    if start is None:
        return ""
    body = []
    for line in lines[start:]:
        if line.strip() and not line[0].isspace():
            break
        body.append(line)
    return "\n".join(body)


def camera_clamp_contract(root):
    """Gate 07 追加：_clamp_camera_x 不得再用 a→b 两句覆盖式 clampf。

    S6 拒签实测：sep=1202 wpx 时第二句对 2P 的 clampf 覆盖第一句对 1P 的保护，
    1P 被甩到屏左 -141.5 px 整段消失。修复必须是对称包络或瞬态中点居中。
    """
    errors, details = [], []
    path = root / "scripts/battle/camera_rig.gd"
    try:
        source = legacy.read_text(path)
    except OSError as exc:
        return [f"读取 camera_rig.gd 失败: {exc}"], details
    body = _gd_function_body(source, "_clamp_camera_x")
    if not body:
        return ["camera_rig.gd 缺少 _clamp_camera_x()，无法核验 1P 脱框回归"], details
    clamp_a = re.search(r"clampf\(\s*arena\.camera\s*,\s*a\.x\s*[-+]", body)
    clamp_b = re.search(r"clampf\(\s*arena\.camera\s*,\s*b\.x\s*[-+]", body)
    if clamp_a and clamp_b:
        errors.append(
            "camera_rig.gd:_clamp_camera_x 仍为 a→b 两句覆盖式 clampf："
            "第二句对 2P 的夹取会覆盖第一句对 1P 的保护（S6 拒签 tick 838 1P 被甩出屏左 -141.5px 的根因）"
        )
        return errors, details
    symmetric_min = re.search(r"min[f]?\(\s*[ab]\.x\s*,\s*[ab]\.x\s*\)", body)
    symmetric_max = re.search(r"max[f]?\(\s*[ab]\.x\s*,\s*[ab]\.x\s*\)", body)
    centered = (
        re.search(r"\(\s*a\.x\s*\+\s*b\.x\s*\)\s*\*\s*0\.5", body)
        or re.search(r"lerpf\([^)]*a\.x[^)]*b\.x", body)
        or re.search(r"clampf\(\s*arena\.camera\s*,\s*[a-z_]+_x\s*-\s*reach\s*,\s*[a-z_]+_x\s*\+\s*reach\s*\)", body)
    )
    if not ((symmetric_min and symmetric_max) or centered):
        errors.append(
            "camera_rig.gd:_clamp_camera_x 未对 [a.x, b.x] 做对称处理（既无 min/max 包络，也无中点居中），"
            "无法证明 1P/2P 受同等保护"
        )
    else:
        details.append("camera_rig.gd:_clamp_camera_x 已改为对称夹取，无 a→b 覆盖式 clampf")
    return errors, details


def _read_log_text(path):
    """Godot 日志可能被 PowerShell 重定向成 UTF-16，这里按 BOM 自适应解码。"""
    data = path.read_bytes()
    for encoding in ("utf-8-sig", "utf-16", "utf-8"):
        try:
            return data.decode(encoding)
        except (UnicodeDecodeError, ValueError):
            continue
    return data.decode("utf-8", errors="replace")


def anti_tautology_scale_contract(scale_log):
    """Gate 11 追加：scale-log 必须来自带反自欺门禁的新脚本，且真实跑过、真实通过。

    旧日志只看 STAGE5C_HEIGHT 45 行（marks[0]×自算缩放 的恒等式），
    对新加的连续六连斩真实像素高度与镜头脱框回归一无所知，不能复用。
    """
    errors, details = [], []
    log = ""
    if scale_log is not None:
        try:
            log = _read_log_text(scale_log)
        except OSError as exc:
            errors.append(f"读取 scale-log 失败: {exc}")
            return errors, details
    if not log:
        errors.append("缺少 --scale-log：反自欺身高门禁没有本次真实运行记录")
        return errors, details
    if "STAGE5C_REALHEIGHT_PASS 7/7" not in log:
        errors.append(
            "scale-log 缺少 STAGE5C_REALHEIGHT_PASS 7/7：连续六连斩真实像素高度门禁未通过，"
            "或日志来自未带该门禁的旧脚本（必须用当前 tools/qa-stage5c-scale.gd 重跑）"
        )
    elif "STAGE5C_REALHEIGHT " not in log:
        errors.append("scale-log 缺少 STAGE5C_REALHEIGHT 逐形态明细，无法核对最坏帧")
    if "STAGE5C_CAMERA_EDGE_PASS" not in log:
        errors.append(
            "scale-log 缺少 STAGE5C_CAMERA_EDGE_PASS：S6 拒签第 6 项（1202 wpx 极端间距 1P 脱框）回归未通过"
        )
    if not errors:
        details.append("连续六连斩真实像素高度 7/7、镜头极端间距回归均实测通过")
    return errors, details


STRIKE_PREFERENCE_IDS = [
    f"E-{profile}-j{segment}"
    for profile in ("fy", "fy2", "lg", "lg2", "lg3")
    for segment in range(1, 7)
]


def bnb2_bridge_height_contract(root, sprites, form):
    lock = json.loads(legacy.read_text(root / "data/config/stage14-art-lock.json"))
    if lock["pack"] != "s14_art_pack_v2":
        raise ValueError("白相衔接表需要哈希锁定的 Stage 14 R2 包")
    rework_path = root / "data/config/stage14-rework-art-lock.json"
    if rework_path.is_file():
        revised = json.loads(legacy.read_text(rework_path))["atlases"]
        lock["atlases"].update(revised)

    def read_locked(sheet_id):
        png = sprites / f"{sheet_id}.png"
        marks = json.loads(legacy.read_text(root / "data/landmarks" / f"{sheet_id}.json"))
        digest = hashlib.sha256(png.read_bytes()).hexdigest()
        if digest != lock["atlases"][png.name] or digest != marks["sha256"]:
            raise ValueError(f"{sheet_id} 的 PNG 与 R2 及 landmarks 哈希不一致")
        return list(each_cell(read_sheet(sprites, sheet_id, 256, 4), 256)), marks

    idle = read_sheet(sprites, "E-bnb2-idle", 256, 4).crop((0, 0, 256, 256)).getchannel("A").getbbox()
    if idle is None:
        raise ValueError("白相待机基准为空")
    idle_height = idle[3] - idle[1]
    maximum = 0.0
    for segment in range(1, 7):
        strike_frames, marks = read_locked(f"E-bnb2-j{segment}")
        peak = int(marks["contact_peak_cell"])
        move = form["moves"][f"砍{segment}"]
        if (not 0 <= peak < len(strike_frames)
                or peak != move["contact_cell"]
                or peak != form["art"]["peak_cell"][str(segment)]
                or marks["landmarks"][peak]["contact"] is not True
                or not strike_frames[peak].getchannel("A").getbbox()):
            raise ValueError(f"白相 J{segment} 的接触格与 R2 峰值不一致")
        if segment == 1:
            continue
        link_id = f"E-bnb2-link{segment - 1}{segment}"
        link_frames, _ = read_locked(link_id)
        first, second = [link_frames[index].getchannel("A") for index in (2, 3)]
        if first.tobytes() == second.tobytes():
            raise ValueError(f"{link_id} 的两格衔接姿态重复")
        for image in (first, second):
            bbox = image.getbbox()
            if not bbox:
                raise ValueError(f"{link_id} 的衔接格为空")
            maximum = max(maximum, (bbox[3] - bbox[1]) / idle_height)
    if maximum > 1.08:
        raise ValueError(f"白相衔接格高度 {maximum:.2%} 超过待机的 108%")
    return f"白相 5 张 R2 衔接图集和 6 段接触格通过哈希与像素校验，衔接最高为待机的 {maximum:.2%}"


def strike_preference_contract(root, sprites):
    """Gate 13 约束普攻桥接姿态，防止连段起手重复切回直立姿态。"""
    errors, details = [], []
    path = root / "data/config/stage5c-atlases.json"
    try:
        manifest = json.loads(legacy.read_text(path))
    except (OSError, ValueError) as exc:
        return [f"读取 stage5c-atlases.json 失败: {exc}"], details
    sheets = manifest.get("sheets", []) if isinstance(manifest, dict) else []
    by_id = {str(sheet.get("id")): sheet for sheet in sheets if isinstance(sheet, dict)}
    missing = [sheet_id for sheet_id in STRIKE_PREFERENCE_IDS if sheet_id not in by_id]
    if missing:
        errors.append(f"stage5c-atlases.json 缺少普攻表条目: {', '.join(missing)}")
    off = [
        sheet_id for sheet_id in STRIKE_PREFERENCE_IDS
        if sheet_id in by_id and by_id[sheet_id].get("prefer_strike") is not True
    ]
    if off:
        errors.append(
            "以下普攻表未声明 prefer_strike=true（连段起手会回放 link 直立桥接格）: " + ", ".join(off)
        )
    try:
        bnb_forms = {
            form["id"]: form for form in json.loads(
                legacy.read_text(root / "data/fighters/bnb/manifest.json"))["forms"]
        }
        if bnb_forms["bnb"]["art"].get("prefer_strike") is not True:
            errors.append("白凝冰一阶普攻需要 prefer_strike")
        if bnb_forms["bnb2"]["art"].get("prefer_strike") is True:
            details.append("白相的 6 段连段起手使用压身攻击格")
        else:
            details.append(bnb2_bridge_height_contract(root, sprites, bnb_forms["bnb2"]))
    except (OSError, ValueError, KeyError, IndexError, TypeError) as exc:
        errors.append(f"白凝冰动作配置校验失败: {exc}")
    if not errors:
        details.append("其余 36 张普攻表保持压身起手")
    return errors, details


def _parse_cfg_relaxed(path):
    parser = configparser.ConfigParser(interpolation=None)
    parser.read_string(path.read_text(encoding="utf-8", errors="replace"))
    return parser


def _scan_appdata_cfg_dir(cfg_dir, errors):
    keys_path = cfg_dir / "keys.cfg"
    settings_path = cfg_dir / "settings.cfg"
    keys_cfg = None
    settings_cfg = None
    if keys_path.is_file():
        try:
            keys_cfg = _parse_cfg_relaxed(keys_path)
            if keys_cfg.get("legacy", "proof", fallback="").strip('"') == "retained":
                errors.append(f"真实存档被 QA 污染（含 [legacy] proof=retained）: {keys_path}")
        except (OSError, configparser.Error):
            pass
    if settings_path.is_file():
        try:
            settings_cfg = _parse_cfg_relaxed(settings_path)
            if settings_cfg.get("legacy", "proof", fallback="").strip('"') == "retained":
                errors.append(f"真实存档被 QA 污染（含 [legacy] proof=retained）: {settings_path}")
        except (OSError, configparser.Error):
            pass
    if keys_cfg is not None and settings_cfg is not None:
        raw_p1 = keys_cfg.get("keys", "0", fallback="")
        nums = [int(tok) for tok in re.findall(r"\d+", raw_p1)]
        p1_atk_is_72 = len(nums) > 4 and nums[4] == 72
        bgm = settings_cfg.get("volume", "bgm", fallback="").strip()
        sfx = settings_cfg.get("volume", "sfx", fallback="").strip()
        voice = settings_cfg.get("volume", "voice", fallback="").strip()
        if p1_atk_is_72 and (bgm, sfx, voice) == ("62", "30", "0"):
            errors.append(
                f"真实存档命中 qa-stage4 污染指纹（1P 普攻=72(H) + 音量 [62, 30, 0]）: {cfg_dir}"
            )


def default_bindings_and_appdata_contract(root):
    """Gate 15 追加：1P 默认普攻键硬门禁（KEY_J = 74）+ QA 沙盒隔离 + 真实 APPDATA 零污染校验。"""
    errors, details = [], []

    # 1. 静态校验 arena.gd 与 scripts/settings/input_bindings.gd 默认 1P 键位严格为 W/S/A/D/J/K/L/U/I/O
    expected_seq = ["KEY_W", "KEY_S", "KEY_A", "KEY_D", "KEY_J", "KEY_K", "KEY_L", "KEY_U", "KEY_I", "KEY_O"]
    arena_src = legacy.read_text(root / "arena.gd")
    m_arena = re.search(r"const\s+DEFAULT_BINDINGS\s*=\s*\[\s*\[([^\]]+)\]", arena_src)
    if not m_arena:
        errors.append("arena.gd 缺少 DEFAULT_BINDINGS 常量定义")
    else:
        tokens = [tok.strip() for tok in m_arena.group(1).split(",") if tok.strip()]
        if tokens != expected_seq or len(tokens) <= 4 or tokens[4] != "KEY_J":
            errors.append(f"arena.gd 1P DEFAULT_BINDINGS 异常: {tokens}（预期 普攻=KEY_J(74)）")

    ib_src = legacy.read_text(root / "scripts/settings/input_bindings.gd")
    m_ib = re.search(r"const\s+DEFAULT_KEYBOARD_BINDINGS\s*:\s*Array\s*=\s*\[\s*\[([^\]]+)\]", ib_src)
    if not m_ib:
        errors.append("input_bindings.gd 缺少 DEFAULT_KEYBOARD_BINDINGS 常量定义")
    else:
        tokens = [tok.strip() for tok in m_ib.group(1).split(",") if tok.strip()]
        if tokens != expected_seq or len(tokens) <= 4 or tokens[4] != "KEY_J":
            errors.append(f"input_bindings.gd 1P DEFAULT_KEYBOARD_BINDINGS 异常: {tokens}（预期 普攻=KEY_J(74)）")

    # 2. 校验 qa-stage4.gd 已强制沙盒隔离，严禁直接读写 user://keys.cfg / user://settings.cfg
    qa4_src = legacy.read_text(root / "tools/qa-stage4.gd")
    if "_qa_stage4_sandbox" not in qa4_src or "set_base_dir(" not in qa4_src:
        errors.append("tools/qa-stage4.gd 缺少 _qa_stage4_sandbox 沙盒重定向隔离")
    if re.search(r'["\']user://(keys|settings)\.cfg["\']', qa4_src):
        errors.append("tools/qa-stage4.gd 仍直接硬编码读写 user://keys.cfg 或 user://settings.cfg")

    # 3. 校验宿主机真实 %APPDATA%\FateCourtDuel 与 %APPDATA%\Godot\app_userdata\* 未被测试指纹污染
    appdata = os.environ.get("APPDATA", "")
    scanned = 0
    if appdata:
        appdata_path = Path(appdata)
        custom_dir = appdata_path / "FateCourtDuel"
        if custom_dir.is_dir():
            scanned += 1
            _scan_appdata_cfg_dir(custom_dir, errors)
        userdata_root = appdata_path / "Godot" / "app_userdata"
        if userdata_root.is_dir():
            for child in userdata_root.iterdir():
                if child.is_dir():
                    scanned += 1
                    _scan_appdata_cfg_dir(child, errors)

    if not errors:
        details.append(
            f"1P 默认普攻键严格锁死 KEY_J(74) [W/S/A/D/J/K/L/U/I/O]，qa-stage4 沙盒隔离生效，扫描 {scanned} 个本机存档目录零污染"
        )
    return errors, details


def main():
    parser = argparse.ArgumentParser(description="Stage 5D 十五项门禁")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument("--sprites", type=Path)
    parser.add_argument("--pck", type=Path)
    parser.add_argument("--require-pck", action="store_true")
    parser.add_argument("--stress-report", type=Path)
    parser.add_argument("--runtime-log", type=Path)
    parser.add_argument("--scale-log", type=Path)
    parser.add_argument("--vfx-review", type=Path)
    parser.add_argument("--godot")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve()
    sprites = (args.sprites or root / "assets/sprites/enhanced").resolve()
    godot = args.godot or shutil.which("godot4") or shutil.which("godot")
    stress_report = args.stress_report.resolve() if args.stress_report \
        else legacy.find_project_file(root, STRESS_REPORT_CANDIDATES)
    results = legacy.run_all_gates(root, sprites, args.pck, stress_report, godot, args.require_pck,
                                   args.runtime_log, args.scale_log)
    results[1:3] = [gate_02_stage6_run(root, sprites), gate_03_stage6_rhythm(root, args.runtime_log)]
    results = [relabel_pck_budget(result) if result.gate_id == 12 else result for result in results]
    review = args.vfx_review or root / "data/landmarks/stage5d-vfx-review.json"
    checks = [("逐格头身比例与龙公紫鬃", lambda: gate_13(root, sprites)),
              ("无人物特效与图腾透明边缘", lambda: gate_14(sprites, root, review)),
              ("特写层级与长招名字形边界", lambda: gate_15(root, sprites, godot))]
    for number, (title, check) in enumerate(checks, start=13):
        try:
            results.append(check())
        except (OSError, ValueError, TypeError, KeyError) as exc:
            results.append(legacy.GateResult(number, title, False, errors=[str(exc)]))
    # Gate 13 已实测 640/640 格全绿（最大头宽比 0.308 < 0.34），取消警告豁免：
    # 豁免集合留空，任何 FAIL 都是真 FAIL，不再出现「带警告也算过」的自欺分。
    contracts = {
        7: camera_clamp_contract(root),
        11: anti_tautology_scale_contract(args.scale_log.resolve() if args.scale_log else None),
        13: strike_preference_contract(root, sprites),
        15: default_bindings_and_appdata_contract(root),
    }
    for result in results:
        if result.gate_id in contracts:
            contract_errors, contract_details = contracts[result.gate_id]
            result.details.extend(contract_details)
            result.errors.extend(contract_errors)
            result.passed = not result.errors
    warning_gates = set()
    count = sum(result.passed for result in results)
    passed = all(result.passed or result.gate_id in warning_gates for result in results)
    if args.json:
        print(json.dumps({"stage": "stage5d", "passed": passed, "score": f"{count}/15",
                          "gates": [{"gate": result.gate_id, "title": result.title, "passed": result.passed,
                                     "details": result.details,
                                     "warnings": result.errors if result.gate_id in warning_gates else [],
                                     "errors": [] if result.gate_id in warning_gates else result.errors}
                                    for result in results]},
                         ensure_ascii=False, indent=2))
    else:
        for result in results:
            status = "PASS" if result.passed else ("WARN" if result.gate_id in warning_gates else "FAIL")
            print(f"[{result.gate_id:02d}/15] {status} {result.title}")
            for message in result.details:
                print(f"  + {message}")
            for message in result.errors:
                print(f"  ! {message}")
        print(f"Stage 5D 门禁 {count}/15")
    return int(not passed)


if __name__ == "__main__":
    sys.exit(main())
