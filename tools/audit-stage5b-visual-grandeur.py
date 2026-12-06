#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
《宿命决战·王庭之战（fate-v5）》Stage 5B 视觉恢宏度与疾奔生态硬门禁质检器
tools/audit-stage5b-visual-grandeur.py

零第三方依赖（纯 Python 3 标准库，内置原生 PNG 像素解码器与 GDScript 控制流审计器）。
在完整继承 Stage 5A 全部 9 道硬门禁（Gate 1..9）的基础上，追加 6 道不可作弊的 Stage 5B
视觉面积 / 疾奔动画 / 原生高清分辨率 / 全门禁聚合门禁（Gate 10..15）：
  [5B-1 / Gate 10] No Blue-Ripple fy-SI:
      metrics/fx-metrics.csv (candidate) 中 fy-SI-hit 必须满足:
      visible_peak_area_pct >= 22.0 AND bbox_peak_width >= 360 AND bbox_peak_height >= 300
  [5B-2 / Gate 11] Grand lg-I (撼世龙锤):
      metrics/fx-metrics.csv (candidate) 中必须存在 lg-I-hit 且满足:
      visible_peak_area_pct >= 18.0 AND bbox_peak_width >= 320 AND bbox_peak_height >= 260
  [5B-3 / Gate 12] Grand lg-WI (龙啸波):
      metrics/fx-metrics.csv (candidate) 中必须存在 lg-WI-hit 且满足:
      bbox_peak_width >= 600
  [5B-4 / Gate 13] Zero Stiff C-*-walk Fallback:
      metrics/scale.csv 中全部 5 形态 (fy, fy2, lg, lg2, lg3) 在 pose == "走" 上
      必须使用 stage4b/E-*-run（严禁回退 stage3c/C-*-walk）且 ground_velocity_world >= 13.0
  [5B-5 / Gate 14] Native Crisp Resolution:
      stage4b-animation.json 所有 runtime_cell >= [256, 256] 且
      stage4b-assets.json 注册了 vfx_mega (512x512) 资产
  [5B-6 / Gate 15] All Stage 5A Gates:
      Stage 5A 全部 9 道硬门禁（0 自动回气、0 L/J 漏特效、完整 cancel_into、480 lg_berserk_ticks、
      0.50 fy2 复活、<= 5% 全格腾空高度偏差、恒定镜头、确定性 AI）全部通过。

任一门禁不通过直接 sys.exit(1)。
"""

from __future__ import annotations

import argparse
import copy
import csv
import json
import math
import os
import re
import struct
import sys
import zlib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Set, Tuple


NORMAL_SLOTS: Tuple[str, ...] = ("砍1", "砍2", "砍3", "砍4", "砍5")
CHAIN_CANCEL_SLOTS: Tuple[str, ...] = ("砍1", "砍2", "砍3", "砍4")
REQUIRED_CANCEL_TARGETS: Tuple[str, ...] = ("背身", "砍技1", "砍技2", "招3", "必杀", "上必杀")
ALL_PROFILES: Tuple[str, ...] = ("fy", "fy2", "lg", "lg2", "lg3")
LG_PROFILES: Tuple[str, ...] = ("lg", "lg2", "lg3")
ULT_SLOTS: Tuple[str, ...] = ("必杀", "上必杀", "超必杀", "空中必杀")

# Stage 5B 不可作弊阈值常量
FY_SI_MIN_AREA_PCT: float = 22.0
FY_SI_MIN_WIDTH: float = 360.0
FY_SI_MIN_HEIGHT: float = 300.0

LG_I_MIN_AREA_PCT: float = 18.0
LG_I_MIN_WIDTH: float = 320.0
LG_I_MIN_HEIGHT: float = 260.0

LG_WI_MIN_WIDTH: float = 600.0

WALK_POSE_NAME: str = "走"
MIN_GROUND_VELOCITY_WORLD: float = 13.0

MIN_RUNTIME_CELL: Tuple[int, int] = (256, 256)
MIN_VFX_MEGA_SIZE: Tuple[int, int] = (512, 512)

SKIP_DIRS: Set[str] = {
    ".git",
    ".godot",
    ".import",
    "__pycache__",
    "node_modules",
    ".venv",
    "venv",
}


@dataclass
class GateResult:
    gate_id: int
    stage_tag: str  # "5A" | "5B"
    title: str
    passed: bool
    details: List[str] = field(default_factory=list)
    errors: List[str] = field(default_factory=list)


# ============================================================================
# 通用文件定位、GDScript 解析与纯标准库 PNG 像素解码工具
# ============================================================================


def find_project_file(root: Path, candidates: Sequence[str], fallback_name: Optional[str] = None) -> Optional[Path]:
    for rel in candidates:
        p = root / rel
        if p.is_file():
            return p
    if fallback_name:
        matches: List[Path] = []
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            if fallback_name in filenames:
                matches.append(Path(dirpath) / fallback_name)
        if matches:
            matches.sort(key=lambda item: (len(item.parts), str(item)))
            return matches[0]
    return None


def safe_relpath(path: Path, root: Path) -> str:
    try:
        return str(path.resolve().relative_to(root.resolve()))
    except ValueError:
        return str(path)


def find_battle_logs(root: Path, explicit_logs: Sequence[str]) -> List[Path]:
    found: List[Path] = []
    seen: Set[Path] = set()
    for raw in explicit_logs:
        p = Path(raw).resolve()
        if p.is_file() and p not in seen:
            seen.add(p)
            found.append(p)
        elif p.is_dir():
            for child in sorted(p.rglob("*")):
                if child.is_file() and child.suffix.lower() in {".log", ".txt", ".jsonl"} and child not in seen:
                    seen.add(child)
                    found.append(child)

    for rel_dir in ("logs", "reports", "artifacts", "build/logs", "test_output", "tmp/logs"):
        d = root / rel_dir
        if not d.is_dir():
            continue
        for child in sorted(d.rglob("*")):
            if child.is_file() and child.suffix.lower() in {".log", ".txt", ".jsonl"}:
                resolved = child.resolve()
                if resolved not in seen:
                    seen.add(resolved)
                    found.append(resolved)
    return found


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig")


def parse_finite_float(raw: Any) -> Optional[float]:
    if raw is None:
        return None
    s = str(raw).strip().replace("%", "")
    if not s:
        return None
    try:
        v = float(s)
    except ValueError:
        return None
    if not math.isfinite(v):
        return None
    return v


def strip_gd_comment_and_strings(line: str) -> str:
    """剥离 GDScript 单行中的字符串字面量内容与 # 行尾注释，保留语法骨架。"""
    out: List[str] = []
    i = 0
    n = len(line)
    in_quote: Optional[str] = None
    while i < n:
        ch = line[i]
        if in_quote is not None:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == in_quote:
                in_quote = None
                out.append('"')
            i += 1
            continue
        if ch in ('"', "'"):
            in_quote = ch
            out.append('"')
            i += 1
            continue
        if ch == "#":
            break
        out.append(ch)
        i += 1
    return "".join(out)


def strip_gd_comment_keep_strings(line: str) -> str:
    """剥离 GDScript 的 # 注释，但完整保留字符串字面量（用于检查中文槽位名如 '瞬步'、'必杀'）。"""
    out: List[str] = []
    i = 0
    n = len(line)
    in_quote: Optional[str] = None
    while i < n:
        ch = line[i]
        if in_quote is not None:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(line[i + 1])
                i += 2
                continue
            if ch == in_quote:
                in_quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            in_quote = ch
            out.append(ch)
            i += 1
            continue
        if ch == "#":
            break
        out.append(ch)
        i += 1
    return "".join(out)


def indent_width(line: str) -> int:
    width = 0
    for ch in line:
        if ch == "\t":
            width += 4
        elif ch == " ":
            width += 1
        else:
            break
    return width


def extract_gd_function(source: str, func_name: str) -> Optional[Tuple[int, List[Tuple[int, str]]]]:
    """提取顶层/类内 `func <func_name>(...)` 的 (起始行号, [(行号, 去注释保留字符串行), ...])。"""
    lines = source.splitlines()
    pattern = re.compile(rf"^(\s*)func\s+{re.escape(func_name)}\s*\(")
    start_idx = -1
    base_indent = 0
    for idx, raw in enumerate(lines):
        code = strip_gd_comment_keep_strings(raw)
        m = pattern.match(code)
        if m:
            start_idx = idx
            base_indent = indent_width(m.group(1))
            break
    if start_idx < 0:
        return None

    body: List[Tuple[int, str]] = []
    for idx in range(start_idx + 1, len(lines)):
        code = strip_gd_comment_keep_strings(lines[idx]).rstrip()
        if not code.strip():
            continue
        ind = indent_width(code)
        if ind <= base_indent and re.match(r"^\s*(func|class|static\s+func|signal|const|var|@)\b", code):
            break
        if ind <= base_indent:
            break
        body.append((idx + 1, code))
    return start_idx + 1, body


def extract_gd_const_string_sets(source: str) -> Dict[str, Set[str]]:
    """提取 GDScript 中的 `const NAME = ["...", ...]` 字符串集合，便于解析命名常量早退列表。"""
    consts: Dict[str, Set[str]] = {
        "NORMAL_SLOTS": set(NORMAL_SLOTS),
        "Fighter.NORMAL_SLOTS": set(NORMAL_SLOTS),
        "arena.Fighter.NORMAL_SLOTS": set(NORMAL_SLOTS),
    }
    clean_lines = [strip_gd_comment_keep_strings(ln) for ln in source.splitlines()]
    joined = "\n".join(clean_lines)
    for m in re.finditer(r"\bconst\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=\s*\[([^\]]*)\]", joined, re.S):
        name = m.group(1)
        items = set(re.findall(r'["\']([^"\']+)["\']', m.group(2)))
        if items:
            consts[name] = items
    return consts


def deep_merge(base: Dict[str, Any], patch: Dict[str, Any]) -> Dict[str, Any]:
    out = copy.deepcopy(base)
    for k, v in patch.items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = deep_merge(out[k], v)
        else:
            out[k] = copy.deepcopy(v)
    return out


# ============================================================================
# 纯 Python 标准库 PNG 解码器（支持 RGBA/RGB/Grayscale/Indexed + 5 种滤波器）
# ============================================================================


def _paeth_predictor(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa = abs(p - a)
    pb = abs(p - b)
    pc = abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def read_png_dimensions(path: Path) -> Tuple[int, int]:
    """快速读取 PNG IHDR 的 (width, height)。"""
    raw = path.read_bytes()
    if len(raw) < 24 or raw[:8] != b"\x89PNG\r\n\x1a\n" or raw[12:16] != b"IHDR":
        raise ValueError(f"{path} 不是合法的 PNG 文件")
    width, height = struct.unpack(">II", raw[16:24])
    return width, height


def decode_png_alpha(path: Path) -> Tuple[int, int, bytearray]:
    """
    纯标准库解码 PNG，返回 (width, height, alpha_grid)，其中 alpha_grid 长度为 width * height，
    每个元素为 0..255 的像素不透明度。
    """
    raw = path.read_bytes()
    if len(raw) < 24 or raw[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path} 不是合法的 PNG 文件")

    pos = 8
    width = height = bit_depth = color_type = interlace = -1
    trns: Optional[bytes] = None
    idat_parts: List[bytes] = []

    while pos + 8 <= len(raw):
        length = struct.unpack(">I", raw[pos : pos + 4])[0]
        chunk_type = raw[pos + 4 : pos + 8]
        chunk_data = raw[pos + 8 : pos + 8 + length]
        pos += 12 + length

        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, comp, filt, interlace = struct.unpack(">IIBBBBB", chunk_data[:13])
            if comp != 0 or filt != 0:
                raise ValueError(f"{path} 使用了不支持的 PNG 压缩/滤波头: comp={comp}, filter={filt}")
        elif chunk_type == b"tRNS":
            trns = chunk_data
        elif chunk_type == b"IDAT":
            idat_parts.append(chunk_data)
        elif chunk_type == b"IEND":
            break

    if width <= 0 or height <= 0:
        raise ValueError(f"{path} IHDR 尺寸非法: {width}x{height}")
    if interlace != 0:
        raise ValueError(f"{path} 为隔行扫描 PNG（interlace={interlace}），请导出标准非隔行序列帧")

    channels_map = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
    if color_type not in channels_map:
        raise ValueError(f"{path} 不支持的 PNG color_type={color_type}")
    channels = channels_map[color_type]

    if bit_depth not in (1, 2, 4, 8, 16):
        raise ValueError(f"{path} 不支持的 PNG bit_depth={bit_depth}")

    bpp = max(1, (channels * bit_depth + 7) // 8)
    stride = (width * channels * bit_depth + 7) // 8
    decompressed = zlib.decompress(b"".join(idat_parts))
    expected_min = height * (1 + stride)
    if len(decompressed) < expected_min:
        raise ValueError(f"{path} IDAT 解压长度不足: {len(decompressed)} < {expected_min}")

    recon = bytearray(height * stride)
    src_offset = 0
    for row in range(height):
        ftype = decompressed[src_offset]
        src_offset += 1
        row_out_start = row * stride
        prev_row_start = (row - 1) * stride

        for i in range(stride):
            x = decompressed[src_offset + i]
            a = recon[row_out_start + i - bpp] if i >= bpp else 0
            b = recon[prev_row_start + i] if row > 0 else 0
            c = recon[prev_row_start + i - bpp] if (row > 0 and i >= bpp) else 0
            if ftype == 0:
                val = x
            elif ftype == 1:
                val = (x + a) & 0xFF
            elif ftype == 2:
                val = (x + b) & 0xFF
            elif ftype == 3:
                val = (x + ((a + b) >> 1)) & 0xFF
            elif ftype == 4:
                val = (x + _paeth_predictor(a, b, c)) & 0xFF
            else:
                raise ValueError(f"{path} 第 {row} 行出现未知 PNG filter={ftype}")
            recon[row_out_start + i] = val
        src_offset += stride

    alpha = bytearray(width * height)
    if color_type == 6:  # RGBA
        if bit_depth == 8:
            for y in range(height):
                r_off = y * stride
                a_off = y * width
                for x in range(width):
                    alpha[a_off + x] = recon[r_off + x * 4 + 3]
        elif bit_depth == 16:
            for y in range(height):
                r_off = y * stride
                a_off = y * width
                for x in range(width):
                    alpha[a_off + x] = recon[r_off + x * 8 + 6]
    elif color_type == 4:  # Grayscale + Alpha
        step = 2 if bit_depth == 8 else 4
        a_byte = 1 if bit_depth == 8 else 2
        for y in range(height):
            r_off = y * stride
            a_off = y * width
            for x in range(width):
                alpha[a_off + x] = recon[r_off + x * step + a_byte]
    elif color_type == 2:  # RGB (+ optional tRNS key color)
        key_rgb: Optional[Tuple[int, int, int]] = None
        if trns and len(trns) >= 6:
            kr, kg, kb = struct.unpack(">HHH", trns[:6])
            if bit_depth == 8:
                key_rgb = (kr & 0xFF, kg & 0xFF, kb & 0xFF)
            else:
                key_rgb = (kr >> 8, kg >> 8, kb >> 8)
        step = 3 if bit_depth == 8 else 6
        mult = 1 if bit_depth == 8 else 2
        for y in range(height):
            r_off = y * stride
            a_off = y * width
            for x in range(width):
                p = r_off + x * step
                rgb = (recon[p], recon[p + mult], recon[p + 2 * mult])
                alpha[a_off + x] = 0 if (key_rgb is not None and rgb == key_rgb) else 255
    elif color_type == 3:  # Palette Indexed
        palette_alpha = [255] * 256
        if trns:
            for idx_t, b_val in enumerate(trns[:256]):
                palette_alpha[idx_t] = b_val
        for y in range(height):
            r_off = y * stride
            a_off = y * width
            if bit_depth == 8:
                for x in range(width):
                    alpha[a_off + x] = palette_alpha[recon[r_off + x]]
            else:
                per_byte = 8 // bit_depth
                mask = (1 << bit_depth) - 1
                for x in range(width):
                    byte_val = recon[r_off + (x // per_byte)]
                    shift = (per_byte - 1 - (x % per_byte)) * bit_depth
                    idx_p = (byte_val >> shift) & mask
                    alpha[a_off + x] = palette_alpha[idx_p]
    elif color_type == 0:  # Grayscale
        key_g: Optional[int] = None
        if trns and len(trns) >= 2:
            kg = struct.unpack(">H", trns[:2])[0]
            key_g = (kg & 0xFF) if bit_depth <= 8 else (kg >> 8)
        for y in range(height):
            r_off = y * stride
            a_off = y * width
            if bit_depth == 8:
                for x in range(width):
                    g = recon[r_off + x]
                    alpha[a_off + x] = 0 if (key_g is not None and g == key_g) else 255
            elif bit_depth == 16:
                for x in range(width):
                    g = recon[r_off + x * 2]
                    alpha[a_off + x] = 0 if (key_g is not None and g == key_g) else 255
            else:
                per_byte = 8 // bit_depth
                mask = (1 << bit_depth) - 1
                for x in range(width):
                    byte_val = recon[r_off + (x // per_byte)]
                    shift = (per_byte - 1 - (x % per_byte)) * bit_depth
                    g = (byte_val >> shift) & mask
                    alpha[a_off + x] = 0 if (key_g is not None and g == key_g) else 255

    return width, height, alpha


def infer_atlas_grid(width: int, height: int, hint: Optional[Tuple[int, int]] = None) -> Tuple[int, int, int, int]:
    """推断图集 (cols, rows, cell_w, cell_h)。优先使用外部元数据，其次正方形横条/网格约定。"""
    if hint and hint[0] > 0 and hint[1] > 0 and width % hint[0] == 0 and height % hint[1] == 0:
        return hint[0], hint[1], width // hint[0], height // hint[1]
    if width >= height and width % height == 0:
        cols = width // height
        return cols, 1, height, height
    for tile in (512, 384, 256, 192, 160, 128, 96, 64):
        if width % tile == 0 and height % tile == 0:
            return width // tile, height // tile, tile, tile
    if height > width and height % width == 0:
        rows = height // width
        return 1, rows, width, width
    return 1, 1, width, height


def measure_cells_bbox_heights(
    width: int,
    height: int,
    alpha: bytearray,
    cols: int,
    rows: int,
    alpha_threshold: int = 16,
) -> List[Tuple[int, int, int]]:
    """返回每个 cell 的 (cell_index, pixel_height, opaque_pixel_count)。"""
    cell_w = width // cols
    cell_h = height // rows
    results: List[Tuple[int, int, int]] = []
    idx = 0
    for r in range(rows):
        y0 = r * cell_h
        for c in range(cols):
            x0 = c * cell_w
            min_y = cell_h
            max_y = -1
            opaque_count = 0
            for ly in range(cell_h):
                row_off = (y0 + ly) * width + x0
                row_slice = alpha[row_off : row_off + cell_w]
                row_hits = sum(1 for a in row_slice if a >= alpha_threshold)
                if row_hits > 0:
                    opaque_count += row_hits
                    if ly < min_y:
                        min_y = ly
                    if ly > max_y:
                        max_y = ly
            px_h = (max_y - min_y + 1) if max_y >= min_y else 0
            results.append((idx, px_h, opaque_count))
            idx += 1
    return results


# ============================================================================
# Stage 5A 九道硬门禁实现（Gate 1..9）
# ============================================================================


def _expr_excludes_dash_and_normals(expr: str, const_sets: Dict[str, Set[str]]) -> Tuple[bool, bool]:
    """分析条件表达式（用于早期 return 守卫）是否覆盖了『瞬步』与『NORMAL_SLOTS 普攻』。"""
    covers_dash = '"瞬步"' in expr or "'瞬步'" in expr
    covers_normals = "NORMAL_SLOTS" in expr
    if not covers_normals and all(f'"{s}"' in expr or f"'{s}'" in expr for s in NORMAL_SLOTS):
        covers_normals = True
    if not covers_normals and re.search(r'begins_with\s*\(\s*["\']砍["\']\s*\)', expr):
        if re.search(r'not\s+.*begins_with\s*\(\s*["\']砍技["\']\s*\)', expr):
            covers_normals = True
    for cname, cset in const_sets.items():
        if re.search(rf"\b{re.escape(cname)}\b", expr):
            if "瞬步" in cset:
                covers_dash = True
            if set(NORMAL_SLOTS).issubset(cset):
                covers_normals = True
    return covers_dash, covers_normals


def gate_1_cast_start_isolation(root: Path, logs: Sequence[Path]) -> GateResult:
    title = 'arena.gd 中 "瞬步"/NORMAL_SLOTS 绝不触发 notify_cast/on_cast_start，且 vfx_renderer.gd 显式早退'
    res = GateResult(1, "5A", title, True)

    arena_path = find_project_file(
        root,
        ("scripts/battle/arena.gd", "scripts/arena.gd", "arena.gd", "src_excerpt/arena_vfx_dispatch.gd"),
        "arena.gd",
    )
    vfx_path = find_project_file(
        root,
        (
            "scripts/battle/vfx_renderer.gd",
            "scripts/vfx/vfx_renderer.gd",
            "scripts/plugins/vfx_renderer.gd",
            "vfx_renderer.gd",
        ),
        "vfx_renderer.gd",
    )

    if arena_path is None:
        res.errors.append("未找到 arena.gd")
    else:
        arena_src = read_text(arena_path)
        arena_consts = extract_gd_const_string_sets(arena_src)

        notify_fn = extract_gd_function(arena_src, "notify_cast")
        notify_guards_dash = False
        notify_guards_normals = False
        if notify_fn is not None:
            _, fn_body = notify_fn
            accum_conds: List[str] = []
            for _, line in fn_body:
                stripped = line.strip()
                if "on_cast_start" in stripped:
                    break
                if re.search(r"\breturn\b", stripped):
                    joined_cond = " ".join(accum_conds + [stripped])
                    d_ok, n_ok = _expr_excludes_dash_and_normals(joined_cond, arena_consts)
                    notify_guards_dash = notify_guards_dash or d_ok
                    notify_guards_normals = notify_guards_normals or n_ok
                elif stripped.startswith(("if ", "elif ")):
                    accum_conds.append(stripped)
        else:
            res.errors.append(f"{safe_relpath(arena_path, root)}: 未找到 func notify_cast 定义")

        lines = [strip_gd_comment_keep_strings(ln) for ln in arena_src.splitlines()]
        move_arm_checked = False

        for idx, line in enumerate(lines):
            if re.match(r'^\s*["\']move["\']\s*:', line):
                move_arm_checked = True
                arm_indent = indent_width(line)
                dash_continued_before = False
                normal_aliases: Set[str] = set()
                active_if_guards: List[Tuple[int, str]] = []

                for j in range(idx + 1, len(lines)):
                    cur = lines[j].rstrip()
                    if not cur.strip():
                        continue
                    cur_ind = indent_width(cur)
                    if cur_ind <= arm_indent:
                        break
                    active_if_guards = [(gi, gc) for (gi, gc) in active_if_guards if gi < cur_ind]
                    s = cur.strip()

                    m_var = re.match(r"var\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=\s*(.+)$", s)
                    if m_var:
                        vname, vexpr = m_var.group(1), m_var.group(2)
                        _, n_cov = _expr_excludes_dash_and_normals(vexpr, arena_consts)
                        if n_cov:
                            normal_aliases.add(vname)

                    if ('"瞬步"' in s or "'瞬步'" in s) and "==" in s and s.startswith("if "):
                        if re.search(r"\bcontinue\b|\breturn\b", s):
                            dash_continued_before = True
                        else:
                            shunbu_ind = cur_ind
                            for k in range(j + 1, min(len(lines), j + 10)):
                                sub_ln = lines[k].rstrip()
                                if not sub_ln.strip():
                                    continue
                                if indent_width(sub_ln) <= shunbu_ind:
                                    break
                                if re.search(r"\b(continue|return)\b", sub_ln):
                                    dash_continued_before = True
                                    break

                    if s.startswith(("if ", "elif ")):
                        active_if_guards.append((cur_ind, s))

                    if re.search(r"\b(notify_cast|on_cast_start)\s*\(", s):
                        guard_context = " ".join([gc for _, gc in active_if_guards] + ([s] if s.startswith("if ") else []))
                        this_dash_safe = notify_guards_dash or dash_continued_before or bool(
                            re.search(r'!=?\s*["\']瞬步["\']|not\s+.*["\']瞬步["\']', guard_context)
                        )
                        this_normal_safe = notify_guards_normals or bool(
                            re.search(r"\bnot\s+.*NORMAL_SLOTS\b|\bnot\s+in\s+.*NORMAL_SLOTS\b", guard_context)
                        )
                        for alias in normal_aliases:
                            if re.search(rf"\bnot\s+{re.escape(alias)}\b", guard_context):
                                this_normal_safe = True
                        for cname, cset in arena_consts.items():
                            if "瞬步" in cset and re.search(rf"\bnot\b.*\b{re.escape(cname)}\b", guard_context):
                                this_dash_safe = True
                            if set(NORMAL_SLOTS).issubset(cset) and re.search(rf"\bnot\b.*\b{re.escape(cname)}\b", guard_context):
                                this_normal_safe = True

                        if not this_dash_safe:
                            res.errors.append(
                                f"{safe_relpath(arena_path, root)}:{j + 1}: \"瞬步\" 未被拦截即可触发 `{s}`（实机按 L 误发远程飞剑根因）"
                            )
                        if not this_normal_safe:
                            res.errors.append(
                                f"{safe_relpath(arena_path, root)}:{j + 1}: NORMAL_SLOTS 普攻未被拦截即可触发 `{s}`（实机按 J 误发远程飞剑根因）"
                            )

        if not move_arm_checked and not (notify_guards_dash and notify_guards_normals):
            res.errors.append(f"{safe_relpath(arena_path, root)}: 未检测到安全的 \"move\" 分发守卫与 notify_cast 守卫")
        elif not res.errors:
            res.details.append(f"{safe_relpath(arena_path, root)}: 瞬步与 NORMAL_SLOTS 已彻底隔离于 notify_cast/on_cast_start 之外")

    if vfx_path is None:
        res.errors.append("未找到 vfx_renderer.gd（需验证 on_cast_start 对普攻/瞬步的显式早退）")
    else:
        vfx_src = read_text(vfx_path)
        vfx_consts = extract_gd_const_string_sets(vfx_src)
        cast_fn = extract_gd_function(vfx_src, "on_cast_start")
        if cast_fn is None:
            res.errors.append(f"{safe_relpath(vfx_path, root)}: 未找到 func on_cast_start 定义")
        else:
            fn_line, fn_body = cast_fn
            vfx_dash_early = False
            vfx_normal_early = False
            var_exprs: Dict[str, str] = {}
            guard_stack: List[Tuple[int, str]] = []

            for _, line in fn_body:
                cur_ind = indent_width(line)
                guard_stack = [(gi, gc) for (gi, gc) in guard_stack if gi < cur_ind]
                s = line.strip()

                if re.search(r"\.(append|push_back)\s*\(|\b(spawn|emit|add_particle|add_effect|create_)\w*\s*\(", s):
                    break

                m_var = re.match(r"var\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=\s*(.+)$", s)
                if m_var:
                    var_exprs[m_var.group(1)] = m_var.group(2)

                if s.startswith(("if ", "elif ")):
                    guard_stack.append((cur_ind, s))

                if re.search(r"\breturn\b", s):
                    expanded = " ".join([gc for _, gc in guard_stack] + [s])
                    for vname, vval in var_exprs.items():
                        if re.search(rf"\b{re.escape(vname)}\b", expanded):
                            expanded += " " + vval
                    d_ok, n_ok = _expr_excludes_dash_and_normals(expanded, vfx_consts)
                    vfx_dash_early = vfx_dash_early or d_ok
                    vfx_normal_early = vfx_normal_early or n_ok

            if not vfx_dash_early:
                res.errors.append(f"{safe_relpath(vfx_path, root)}:{fn_line}: on_cast_start 缺少针对 \"瞬步\" 的显式 return 早退")
            if not vfx_normal_early:
                res.errors.append(f"{safe_relpath(vfx_path, root)}:{fn_line}: on_cast_start 缺少针对普攻 NORMAL_SLOTS 的显式 return 早退")
            if vfx_dash_early and vfx_normal_early:
                res.details.append(f"{safe_relpath(vfx_path, root)}:{fn_line}: on_cast_start 已具备普攻与瞬步显式早退守卫")

    bad_cast_re = re.compile(r"(on_cast_start|vfx_cast|sword_release).*?\bslot\s*=\s*(瞬步|砍[1-5])\b")
    for log_file in logs:
        try:
            for lno, raw_ln in enumerate(read_text(log_file).splitlines(), 1):
                if bad_cast_re.search(raw_ln):
                    res.errors.append(f"实机日志 {log_file.name}:{lno} 捕获普攻/瞬步误触发特效事件: {raw_ln.strip()}")
                    break
        except OSError:
            pass

    res.passed = len(res.errors) == 0
    return res


@dataclass
class _FlowNode:
    kind: str  # "if_chain" | "stmt"
    lineno: int
    text: str = ""
    branches: List[Tuple[str, Optional[str], List["_FlowNode"]]] = field(default_factory=list)


def _find_header_colon(text: str) -> int:
    in_q: Optional[str] = None
    depth = 0
    for idx, ch in enumerate(text):
        if in_q is not None:
            if ch == "\\" and idx + 1 < len(text):
                continue
            if ch == in_q:
                in_q = None
            continue
        if ch in ('"', "'"):
            in_q = ch
        elif ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth = max(0, depth - 1)
        elif ch == ":" and depth == 0:
            if idx + 1 < len(text) and text[idx + 1] == "=":
                continue
            return idx
    return -1


def _parse_gd_flow_block(lines: Sequence[Tuple[int, str]], start: int, parent_indent: int) -> Tuple[List[_FlowNode], int]:
    nodes: List[_FlowNode] = []
    i = start
    n = len(lines)
    while i < n:
        lineno, code = lines[i]
        ind = indent_width(code)
        if ind <= parent_indent:
            break
        s = code.strip()
        m_head = re.match(r"^(if|elif|else)\b(.*)$", s)
        if m_head and m_head.group(1) == "if":
            chain = _FlowNode(kind="if_chain", lineno=lineno)
            while i < n:
                lno_b, code_b = lines[i]
                ind_b = indent_width(code_b)
                if ind_b != ind:
                    break
                sb = code_b.strip()
                mh = re.match(r"^(if|elif|else)\b(.*)$", sb)
                if not mh:
                    break
                kw = mh.group(1)
                if kw == "if" and chain.branches:
                    break
                if kw in ("elif", "else") and not chain.branches:
                    break
                rest = mh.group(2).strip()
                colon_idx = _find_header_colon(rest)
                cond_str: Optional[str] = None
                inline_stmt = ""
                if colon_idx >= 0:
                    cond_part = rest[:colon_idx].strip()
                    inline_stmt = rest[colon_idx + 1 :].strip()
                    cond_str = cond_part if kw != "else" else None
                else:
                    cond_str = rest.rstrip(":").strip() if kw != "else" else None

                sub_nodes: List[_FlowNode] = []
                if inline_stmt:
                    sub_nodes.append(_FlowNode(kind="stmt", lineno=lno_b, text=inline_stmt))
                    i += 1
                else:
                    sub_nodes, i = _parse_gd_flow_block(lines, i + 1, ind)
                chain.branches.append((kw, cond_str, sub_nodes))
                if kw == "else":
                    break
            nodes.append(chain)
        else:
            nodes.append(_FlowNode(kind="stmt", lineno=lineno, text=s))
            i += 1
    return nodes, i


def _eval_vfx_flow_cond(cond: Optional[str], env: Dict[str, bool]) -> Optional[bool]:
    if cond is None:
        return True
    c = cond.strip()
    if c == "behind":
        return env["behind"]
    if c == "not behind" or c == "!behind":
        return not env["behind"]
    if re.fullmatch(r"(arena\.)?suppress_vfx", c):
        return env["suppress_vfx"]
    if re.fullmatch(r"not\s+(arena\.)?suppress_vfx|!(arena\.)?suppress_vfx", c):
        return not env["suppress_vfx"]
    if re.fullmatch(r"(arena\.)?plugins\.vfx\s*!=\s*null|(arena\.)?plugins\.vfx", c):
        return env["plugins_vfx"]
    if re.fullmatch(r"(arena\.)?plugins\.vfx\s*==\s*null|not\s+(arena\.)?plugins\.vfx", c):
        return not env["plugins_vfx"]
    if " and " in c:
        parts = [_eval_vfx_flow_cond(p, env) for p in c.split(" and ")]
        if any(p is False for p in parts):
            return False
        if all(p is True for p in parts):
            return True
        return None
    if " or " in c:
        parts = [_eval_vfx_flow_cond(p, env) for p in c.split(" or ")]
        if any(p is True for p in parts):
            return True
        if all(p is False for p in parts):
            return False
        return None
    return None


def _simulate_draw_nodes(nodes: Sequence[_FlowNode], env: Dict[str, bool], calls: Set[str]) -> bool:
    for node in nodes:
        if node.kind == "stmt":
            for m in re.finditer(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(", node.text):
                calls.add(m.group(1))
            if re.match(r"^return\b", node.text):
                return True
        elif node.kind == "if_chain":
            matched_known_true = False
            for _, cond, body in node.branches:
                val = _eval_vfx_flow_cond(cond, env)
                if val is True:
                    matched_known_true = True
                    if _simulate_draw_nodes(body, env, calls):
                        return True
                    break
                elif val is False:
                    continue
                else:
                    _simulate_draw_nodes(body, env, calls)
            if matched_known_true:
                continue
    return False


def gate_2_fallback_vfx_never_swallowed(root: Path) -> GateResult:
    title = "fallback_vfx.gd 中 draw_ground_effects() 与 draw_front_effects() 在挂载 plugins.vfx 时必执行"
    res = GateResult(2, "5A", title, True)

    fb_path = find_project_file(
        root,
        ("scripts/battle/fallback_vfx.gd", "scripts/fallback_vfx.gd", "fallback_vfx.gd"),
        "fallback_vfx.gd",
    )
    if fb_path is None:
        res.errors.append("未找到 scripts/battle/fallback_vfx.gd")
        res.passed = False
        return res

    src = read_text(fb_path)
    fn = extract_gd_function(src, "draw_battle_effects")
    if fn is None:
        res.errors.append(f"{safe_relpath(fb_path, root)}: 未找到 func draw_battle_effects(behind)")
        res.passed = False
        return res

    fn_line, fn_body = fn
    fn_indent = indent_width(src.splitlines()[fn_line - 1])
    flow_nodes, _ = _parse_gd_flow_block(fn_body, 0, fn_indent)

    for node in flow_nodes:
        if node.kind == "if_chain" and node.branches:
            first_cond = node.branches[0][1] or ""
            if "plugins.vfx" in first_cond and "!=" in first_cond and len(node.branches) > 1:
                for kw, _, body in node.branches[1:]:
                    body_txt = " ".join(n.text for n in body if n.kind == "stmt")
                    if "draw_ground_effects" in body_txt or "draw_front_effects" in body_txt:
                        res.errors.append(
                            f"{safe_relpath(fb_path, root)}:{node.lineno}: draw_ground_effects/draw_front_effects 仍挂在 "
                            f"`if plugins.vfx != null` 的 `{kw}` 分支下，挂载 plugins.vfx 时会被直接吞掉！"
                        )
                        break

    calls_behind: Set[str] = set()
    _simulate_draw_nodes(flow_nodes, {"plugins_vfx": True, "suppress_vfx": False, "behind": True}, calls_behind)
    calls_front: Set[str] = set()
    _simulate_draw_nodes(flow_nodes, {"plugins_vfx": True, "suppress_vfx": False, "behind": False}, calls_front)

    if "draw_ground_effects" not in calls_behind:
        res.errors.append(
            f"{safe_relpath(fb_path, root)}:{fn_line}: 当 plugins.vfx != null 且 behind == true 时未执行 draw_ground_effects()"
        )
    if "draw_front_effects" not in calls_front:
        res.errors.append(
            f"{safe_relpath(fb_path, root)}:{fn_line}: 当 plugins.vfx != null 且 behind == false 时未执行 draw_front_effects()"
        )

    if not res.errors:
        res.details.append(
            f"{safe_relpath(fb_path, root)}:{fn_line}: 挂载 plugins.vfx 时 behind=true 必走 draw_ground_effects()，behind=false 必走 draw_front_effects()"
        )

    res.passed = len(res.errors) == 0
    return res


def gate_3_zero_passive_qi_and_no_ult_attacker_qi(root: Path, logs: Sequence[Path]) -> GateResult:
    title = "fighter.gd 正常对战 passive_qi_per_tick == 0（无自动回气）且必杀命中不给攻击方加气"
    res = GateResult(3, "5A", title, True)

    fighter_path = find_project_file(
        root,
        ("scripts/battle/fighter.gd", "scripts/fighter.gd", "fighter.gd"),
        "fighter.gd",
    )
    patch_path = find_project_file(
        root,
        ("data/config/frame-balance-patch.json", "data/frame-balance-patch.json"),
        "frame-balance-patch.json",
    )

    patch_constants: Dict[str, Any] = {}
    if patch_path is not None:
        try:
            patch_data = json.loads(read_text(patch_path))
            patch_constants = patch_data.get("combat_constants", {}) if isinstance(patch_data, dict) else {}
        except Exception as exc:
            res.errors.append(f"解析 {patch_path} 失败: {exc}")

    for rule_rel in ("data/v5-rules.json", "data/config/v5-rules.json", "data/combat-profiles.json", "data/config/combat-profiles.json"):
        rp = root / rule_rel
        if rp.is_file():
            try:
                rdata = json.loads(read_text(rp))
                if isinstance(rdata, dict) and "passive_qi_per_tick" in rdata and "passive_qi_per_tick" not in patch_constants:
                    if abs(float(rdata["passive_qi_per_tick"])) > 1e-9:
                        res.errors.append(f"{rule_rel}: passive_qi_per_tick={rdata['passive_qi_per_tick']} != 0")
            except Exception:
                pass

    if "passive_qi_per_tick" in patch_constants:
        val = float(patch_constants["passive_qi_per_tick"])
        if abs(val) > 1e-9:
            res.errors.append(f"frame-balance-patch.json combat_constants.passive_qi_per_tick = {val} != 0")
        else:
            res.details.append("frame-balance-patch.json: combat_constants.passive_qi_per_tick == 0")

    if fighter_path is None:
        res.errors.append("未找到 fighter.gd")
        res.passed = False
        return res

    f_src = read_text(fighter_path)

    adv_fn = extract_gd_function(f_src, "advance")
    if adv_fn is None:
        res.errors.append(f"{safe_relpath(fighter_path, root)}: 未找到 func advance(other)")
    else:
        _, adv_body = adv_fn
        found_passive_ref = False
        for lineno, line in adv_body:
            s = line.strip()
            if not re.search(r"\bqi\s*(\+=|=)", s):
                continue
            if "passive_qi_per_tick" not in s:
                if re.search(r"\bqi\s*\+\s*(0\.[0-9]*[1-9]|[1-9])|\bqi\s*\+=\s*(0\.[0-9]*[1-9]|[1-9])", s):
                    res.errors.append(
                        f"{safe_relpath(fighter_path, root)}:{lineno}: advance() 仍残留硬编码自动回气 `{s}`"
                    )
            else:
                found_passive_ref = True
                m_def = re.search(r'get\s*\(\s*["\']passive_qi_per_tick["\']\s*,\s*([-+]?[0-9]*\.?[0-9]+)\s*\)', s)
                if m_def:
                    default_qi = float(m_def.group(1))
                    effective_qi = float(patch_constants.get("passive_qi_per_tick", default_qi))
                    if abs(default_qi) > 1e-9 and abs(effective_qi) > 1e-9:
                        res.errors.append(
                            f"{safe_relpath(fighter_path, root)}:{lineno}: passive_qi_per_tick 默认值 {default_qi} 且未被配置归零"
                        )
                    elif abs(default_qi) > 1e-9:
                        res.errors.append(
                            f"{safe_relpath(fighter_path, root)}:{lineno}: fighter.gd 中 passive_qi_per_tick 默认值应为 0（当前为 {default_qi}）"
                        )

        if "passive_qi_per_tick" in f_src:
            for m_const in re.finditer(r"\b(?:const|var)\s+passive_qi_per_tick\s*(?::[^=]+)?=\s*([-+]?[0-9]*\.?[0-9]+)", f_src):
                if abs(float(m_const.group(1))) > 1e-9:
                    res.errors.append(f"{safe_relpath(fighter_path, root)}: passive_qi_per_tick 初始值 {m_const.group(1)} != 0")

        if not any("自动回气" in e or "passive_qi_per_tick" in e for e in res.errors):
            mode_note = "显式 passive_qi_per_tick == 0" if (found_passive_ref or "passive_qi_per_tick" in patch_constants or "passive_qi_per_tick" in f_src) else "advance() 无任何逐帧自动加气语句"
            res.details.append(f"{safe_relpath(fighter_path, root)}: 正常对战无自动回气校验通过（{mode_note}）")

    hit_fn = extract_gd_function(f_src, "take_hit")
    if hit_fn is None:
        res.errors.append(f"{safe_relpath(fighter_path, root)}: 未找到 func take_hit(source, ...)")
    else:
        hit_line, hit_body = hit_fn
        local_vars: Dict[str, str] = {}
        guard_stack: List[Tuple[int, str]] = []
        source_qi_sites = 0

        for lineno, line in hit_body:
            cur_ind = indent_width(line)
            guard_stack = [(gi, gc) for (gi, gc) in guard_stack if gi < cur_ind]
            s = line.strip()

            m_var = re.match(r"var\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=\s*(.+)$", s)
            if m_var:
                local_vars[m_var.group(1)] = m_var.group(2)

            if s.startswith(("if ", "elif ")):
                guard_stack.append((cur_ind, s))

            if re.search(r"\bsource\.qi\s*(\+=|=)", s):
                source_qi_sites += 1
                context = " ".join([gc for _, gc in guard_stack] + [s])
                for vname, vexpr in local_vars.items():
                    if re.search(rf"\b{re.escape(vname)}\b", context):
                        context += " " + vexpr

                excludes_ult = False
                if re.search(r'not\s+.*contains\s*\(\s*["\']必杀["\']\s*\)|["\']必杀["\']\s+not\s+in\b', context):
                    excludes_ult = True
                elif all(f'"{u}"' in context or f"'{u}'" in context for u in ("必杀", "上必杀", "超必杀")):
                    if re.search(r"\bnot\s+in\b|\bnot\b", context):
                        excludes_ult = True
                elif re.search(r"\bno_qi_gain\b|\bgains_qi\b|\bqi_gain\b", context):
                    excludes_ult = True

                if not excludes_ult:
                    res.errors.append(
                        f"{safe_relpath(fighter_path, root)}:{lineno}: take_hit() 中 `{s}` 未排除必杀槽位（必杀/上必杀/超必杀命中仍会给攻击方回气！）"
                    )

        if source_qi_sites == 0:
            res.details.append(f"{safe_relpath(fighter_path, root)}:{hit_line}: take_hit() 无攻击方必杀回气路径")
        elif not any("take_hit()" in e for e in res.errors):
            res.details.append(f"{safe_relpath(fighter_path, root)}:{hit_line}: take_hit() 已严格拦截必杀技给攻击方加气")

    res.passed = len(res.errors) == 0
    return res


def gate_4_normal_cancel_into_table(root: Path) -> GateResult:
    title = 'frame-balance-patch.json 中 砍1..砍4 的 cancel_into 必须包含 "背身","砍技1","砍技2","招3","必杀","上必杀"'
    res = GateResult(4, "5A", title, True)

    patch_path = find_project_file(
        root,
        ("data/config/frame-balance-patch.json", "data/frame-balance-patch.json"),
        "frame-balance-patch.json",
    )
    if patch_path is None:
        res.errors.append("未找到 data/config/frame-balance-patch.json")
        res.passed = False
        return res

    try:
        patch = json.loads(read_text(patch_path))
    except Exception as exc:
        res.errors.append(f"JSON 解析失败: {exc}")
        res.passed = False
        return res

    moves_patch = patch.get("moves_patch", {}) if isinstance(patch, dict) else {}
    if not isinstance(moves_patch, dict):
        res.errors.append("frame-balance-patch.json 缺少 moves_patch 字典")
        res.passed = False
        return res

    profiles_to_check = list(dict.fromkeys(list(ALL_PROFILES) + list(moves_patch.keys())))
    checked_pairs = 0
    for pid in profiles_to_check:
        p_moves = moves_patch.get(pid)
        if not isinstance(p_moves, dict):
            res.errors.append(f"moves_patch 缺少形态 `{pid}`")
            continue
        for idx, slot in enumerate(CHAIN_CANCEL_SLOTS):
            slot_cfg = p_moves.get(slot)
            if not isinstance(slot_cfg, dict):
                res.errors.append(f"moves_patch.{pid} 缺少普攻槽位 `{slot}`")
                continue
            cancel_into = slot_cfg.get("cancel_into")
            if not isinstance(cancel_into, list):
                res.errors.append(f"moves_patch.{pid}.{slot}.cancel_into 缺失或不是数组")
                continue
            cancel_set = {str(x) for x in cancel_into}
            missing = [req for req in REQUIRED_CANCEL_TARGETS if req not in cancel_set]
            next_normal = NORMAL_SLOTS[idx + 1]
            if next_normal not in cancel_set:
                missing.append(next_normal)
            if missing:
                res.errors.append(f"moves_patch.{pid}.{slot}.cancel_into 缺失目标: {missing}（当前={cancel_into}）")
            if slot in cancel_set:
                res.errors.append(f"moves_patch.{pid}.{slot}.cancel_into 严禁包含自身 `{slot}`（同招无限连漏洞）")
            checked_pairs += 1

    if not res.errors:
        res.details.append(
            f"{safe_relpath(patch_path, root)}: 全部 {len(profiles_to_check)} 形态 × 4 段普攻（共 {checked_pairs} 项）cancel_into 均完整包含六大特殊技/必杀及下一段普攻"
        )

    res.passed = len(res.errors) == 0
    return res


def _load_merged_profile_moves(root: Path, errors: List[str]) -> Tuple[Dict[str, Dict[str, Dict[str, Any]]], List[str]]:
    """模拟引擎 `moves.json` (base) -> `combat-profiles.json` -> `frame-balance-patch.json` 三层合并。"""
    loaded_sources: List[str] = []
    base_lg_moves: Dict[str, Dict[str, Any]] = {}

    moves_path = find_project_file(root, ("data/moves.json", "data/config/moves.json"), "moves.json")
    if moves_path is not None:
        try:
            mdata = json.loads(read_text(moves_path))
            loaded_sources.append(safe_relpath(moves_path, root))
            heroes = mdata.get("heroes") if isinstance(mdata, dict) else None
            raw_lg: Dict[str, Any] = {}
            if isinstance(heroes, list) and len(heroes) > 1 and isinstance(heroes[1], dict):
                raw_lg = heroes[1].get("moves", heroes[1])
            elif isinstance(mdata, dict) and isinstance(mdata.get("lg"), dict):
                raw_lg = mdata["lg"]
            for slot, mv in raw_lg.items():
                if isinstance(mv, dict):
                    norm = copy.deepcopy(mv)
                    for k in ("frames", "startup", "active", "recovery"):
                        if isinstance(norm.get(k), (int, float)):
                            norm[k] = int(norm[k]) * 2
                    if isinstance(norm.get("hit_frames"), list):
                        norm["hit_frames"] = [max(1, int(x) * 2 - 1) for x in norm["hit_frames"]]
                    base_lg_moves[slot] = norm
        except Exception as exc:
            errors.append(f"读取 {moves_path} 失败: {exc}")

    profiles_moves: Dict[str, Dict[str, Dict[str, Any]]] = {
        pid: copy.deepcopy(base_lg_moves) for pid in LG_PROFILES
    }

    cp_path = find_project_file(
        root,
        ("data/combat-profiles.json", "data/config/combat-profiles.json"),
        "combat-profiles.json",
    )
    if cp_path is not None:
        try:
            cp_data = json.loads(read_text(cp_path))
            loaded_sources.append(safe_relpath(cp_path, root))
            prof_root = cp_data.get("profiles", cp_data) if isinstance(cp_data, dict) else {}
            if isinstance(prof_root, dict):
                for pid in LG_PROFILES:
                    p_entry = prof_root.get(pid, {})
                    if isinstance(p_entry, dict) and isinstance(p_entry.get("moves"), dict):
                        for slot, mv in p_entry["moves"].items():
                            if isinstance(mv, dict):
                                profiles_moves[pid][slot] = deep_merge(profiles_moves[pid].get(slot, {}), mv)
                                if "hit_frames" in mv:
                                    profiles_moves[pid][slot]["hit_frames"] = list(mv["hit_frames"])
        except Exception as exc:
            errors.append(f"读取 {cp_path} 失败: {exc}")

    patch_path = find_project_file(
        root,
        ("data/config/frame-balance-patch.json", "data/frame-balance-patch.json"),
        "frame-balance-patch.json",
    )
    if patch_path is not None:
        try:
            pdata = json.loads(read_text(patch_path))
            loaded_sources.append(safe_relpath(patch_path, root))
            mp = pdata.get("moves_patch", {}) if isinstance(pdata, dict) else {}
            if isinstance(mp, dict):
                for pid in LG_PROFILES:
                    p_mv = mp.get(pid, {})
                    if isinstance(p_mv, dict):
                        for slot, mv in p_mv.items():
                            if isinstance(mv, dict):
                                profiles_moves[pid][slot] = deep_merge(profiles_moves[pid].get(slot, {}), mv)
                                if "hit_frames" in mv:
                                    profiles_moves[pid][slot]["hit_frames"] = list(mv["hit_frames"])
        except Exception as exc:
            errors.append(f"读取 {patch_path} 失败: {exc}")

    return profiles_moves, loaded_sources


def _resolve_slot_or_move_id(profile_moves: Dict[str, Dict[str, Any]], slot: str, move_id: str) -> Optional[Dict[str, Any]]:
    if slot in profile_moves and isinstance(profile_moves[slot], dict):
        return profile_moves[slot]
    for mv in profile_moves.values():
        if isinstance(mv, dict) and str(mv.get("move_id", "")) == move_id:
            return mv
    return None


def gate_5_dragon_wi_and_lg3_si_9hits(root: Path) -> GateResult:
    title = "lg.wi / lg2.wi / lg3.wi 全部存在且可执行，lg3.si（三气归来）配置为 9 段连续命中"
    res = GateResult(5, "5A", title, True)

    merged_moves, sources = _load_merged_profile_moves(root, res.errors)
    if not sources:
        res.errors.append("未找到任何招式数据文件（moves.json / combat-profiles.json / frame-balance-patch.json）")
        res.passed = False
        return res

    arena_path = find_project_file(
        root,
        ("scripts/battle/arena.gd", "scripts/arena.gd", "arena.gd", "src_excerpt/arena_vfx_dispatch.gd"),
        "arena.gd",
    )
    arena_src = read_text(arena_path) if arena_path is not None else ""

    for pid in LG_PROFILES:
        mid = f"{pid}.wi"
        mv = _resolve_slot_or_move_id(merged_moves.get(pid, {}), "上必杀", mid)
        if not mv:
            res.errors.append(f"缺少 `{mid}`（{pid} 的 `上必杀` 槽位不存在）")
            continue

        frames = int(mv.get("frames", 0) or 0)
        hit_frames_raw = mv.get("hit_frames", [])
        hit_frames = [int(h) for h in hit_frames_raw] if isinstance(hit_frames_raw, list) else []
        damage = float(mv.get("damage", mv.get("power", 0)) or 0)
        style = str(mv.get("style", ""))
        behavior = str(mv.get("behavior", ""))

        if frames <= 0:
            res.errors.append(f"`{mid}` 不可执行: frames={frames} <= 0")
        if not hit_frames:
            res.errors.append(f"`{mid}` 不可执行: hit_frames 为空，无法产生任何打击帧")
        elif any(h < 1 or h > frames for h in hit_frames if frames > 0):
            res.errors.append(f"`{mid}` 打击帧越界: hit_frames={hit_frames}, frames={frames}")
        if damage <= 0:
            res.errors.append(f"`{mid}` 缺少有效伤害数值 (damage={damage})")
        if style in ("", "noop", "noopSkill", "none", "disabled"):
            res.errors.append(f"`{mid}` style='{style}' 为空壳/禁用态，不可执行")
        elif arena_src and arena_path is not None:
            if f'"{style}"' not in arena_src and f"'{style}'" not in arena_src:
                res.errors.append(f"`{mid}` 的 style='{style}' 在 {arena_path.name} 中无对应分发实现")
            if style == "profile_action" and behavior:
                if f'"{behavior}"' not in arena_src and f"'{behavior}'" not in arena_src:
                    res.errors.append(f"`{mid}` 的 behavior='{behavior}' 在 {arena_path.name} 中无对应分发实现")

        if not any(mid in e for e in res.errors):
            res.details.append(f"{mid}: frames={frames}, hit_frames={hit_frames}, style={style or behavior}, damage={damage:g} 可执行")

    lg3_si = _resolve_slot_or_move_id(merged_moves.get("lg3", {}), "超必杀", "lg3.si")
    if not lg3_si:
        res.errors.append("缺少 `lg3.si`（lg3 的 `超必杀` 槽位不存在）")
    else:
        frames = int(lg3_si.get("frames", 0) or 0)
        raw_hits = lg3_si.get("hit_frames", [])
        hits = [int(h) for h in raw_hits] if isinstance(raw_hits, list) else []
        damage = float(lg3_si.get("damage", lg3_si.get("power", 0)) or 0)
        style = str(lg3_si.get("style", ""))

        if frames <= 0:
            res.errors.append(f"`lg3.si` frames={frames} <= 0，不可执行")
        if damage <= 0:
            res.errors.append(f"`lg3.si` 缺少有效伤害数值 (damage={damage})")
        if len(hits) != 9:
            res.errors.append(f"`lg3.si`（三气归来）hit_frames 段数为 {len(hits)}（{hits}），必须严格为 9 段连续命中！")
        else:
            if any(hits[i] >= hits[i + 1] for i in range(8)):
                res.errors.append(f"`lg3.si` hit_frames 非严格递增序列: {hits}")
            if hits[0] < 1 or (frames > 0 and hits[-1] > frames):
                res.errors.append(f"`lg3.si` hit_frames 越出招式总帧长 [1..{frames}]: {hits}")

            min_gap = min(hits[i + 1] - hits[i] for i in range(8))
            fighter_path = find_project_file(root, ("scripts/battle/fighter.gd", "scripts/fighter.gd", "fighter.gd"), "fighter.gd")
            if min_gap < 4 and fighter_path is not None:
                f_txt = read_text(fighter_path)
                if re.search(r"\binvul\s*=\s*4\b", f_txt) and "lg3.si" not in f_txt and "multi_hit" not in f_txt and "hit_invul" not in lg3_si:
                    res.errors.append(
                        f"`lg3.si` 相邻打击帧最小间隔为 {min_gap} 帧 (<4)，会被 fighter.gd 的受击 invul=4 吞掉后续段数: {hits}"
                    )

        if style == "pillar" and arena_src and arena_path is not None:
            m_pillar = re.search(r'["\']pillar["\']\s*:(.*?)(?:\n\s*return\b|\n\t\t["\'][A-Za-z0-9_]+["\']\s*:)', arena_src, re.S)
            pillar_block = m_pillar.group(1) if m_pillar else ""
            for m_arr in re.finditer(r"\[([^\[\]]+)\]\s*\[\s*index\s*\]", pillar_block):
                elem_cnt = len([x for x in m_arr.group(1).split(",") if x.strip()])
                if elem_cnt < 9:
                    res.errors.append(
                        f"`lg3.si` 使用 style='pillar'（9 段），但 {arena_path.name} 的 pillar 分支存在长度为 {elem_cnt} 的 `[...][index]` 直接下标访问！"
                    )
                    break

        if not any("lg3.si" in e for e in res.errors):
            res.details.append(f"lg3.si（{lg3_si.get('name', '三气归来')}）: 9 段连续命中校验通过 hit_frames={hits}, frames={frames}")

    res.passed = len(res.errors) == 0
    return res


def _load_stage4b_grid_hints(stage4b_dir: Path, root: Path) -> Dict[str, Tuple[int, int]]:
    hints: Dict[str, Tuple[int, int]] = {}
    candidate_jsons = list(stage4b_dir.glob("*.json")) if stage4b_dir.is_dir() else []
    for extra in (
        "data/config/stage4b.json",
        "data/stage4b.json",
        "data/config/stage4b-atlases.json",
        "data/config/stage4b-animation.json",
        "data/stage4b-animation.json",
    ):
        p = root / extra
        if p.is_file():
            candidate_jsons.append(p)
    for jp in candidate_jsons:
        try:
            data = json.loads(read_text(jp))
            if isinstance(data, dict):
                for k, v in data.items():
                    if isinstance(v, dict) and "cols" in v and "rows" in v:
                        hints[str(k)] = (int(v["cols"]), int(v["rows"]))
        except Exception:
            pass
    return hints


def _resolve_standing_baseline_px(
    char_id: str,
    stage4b_dir: Path,
    grid_hints: Dict[str, Tuple[int, int]],
    csv_baselines: Dict[str, float],
) -> Tuple[Optional[float], str]:
    patterns = (
        f"E-{char_id}-idle.png",
        f"E-{char_id}-stand.png",
        f"E-{char_id}-standing.png",
        f"E-{char_id}-base.png",
        f"E-{char_id}-ground.png",
        f"E-{char_id}-locomotion.png",
        f"E-{char_id}-move.png",
    )
    for fname in patterns:
        cand = stage4b_dir / fname
        if cand.is_file():
            w, h, alpha = decode_png_alpha(cand)
            cols, rows, _, _ = infer_atlas_grid(w, h, grid_hints.get(cand.stem))
            cells = measure_cells_bbox_heights(w, h, alpha, cols, rows)
            non_empty = [px_h for _, px_h, op in cells if px_h > 0 and op >= 16]
            if non_empty:
                return float(non_empty[0]), f"{fname}#cell0={non_empty[0]}px"

    if char_id in csv_baselines and csv_baselines[char_id] > 0:
        return csv_baselines[char_id], f"scale.csv({char_id})={csv_baselines[char_id]:.1f}px"
    return None, ""


def find_scale_csv_paths(root: Path, explicit_scale_csv: Optional[Path] = None) -> List[Path]:
    paths: List[Path] = []
    if explicit_scale_csv is not None:
        if explicit_scale_csv.is_file():
            return [explicit_scale_csv]
        return []
    candidates = (
        root / "metrics" / "scale.csv",
        root / "art" / "pixel" / "stage4b" / "metrics" / "scale.csv",
        root / "art" / "pixel" / "metrics" / "scale.csv",
        root / "reports" / "metrics" / "scale.csv",
        root / "artifacts" / "metrics" / "scale.csv",
    )
    seen: Set[Path] = set()
    for p in candidates:
        if p.is_file():
            rp = p.resolve()
            if rp not in seen:
                seen.add(rp)
                paths.append(p)
    return paths


def gate_6_airborne_sprite_all_cells_scale(
    root: Path,
    strict_art: bool = False,
    explicit_scale_csv: Optional[Path] = None,
) -> GateResult:
    title = "art/pixel/stage4b/ 下 E-*-air.png 与 scale.csv 所有腾空格（含 cell 1..6）像素高度偏差 <= 5%"
    res = GateResult(6, "5A", title, True)

    stage4b_dir = root / "art" / "pixel" / "stage4b"
    air_pngs = sorted(stage4b_dir.glob("E-*-air.png")) if stage4b_dir.is_dir() else []
    scale_csvs = find_scale_csv_paths(root, explicit_scale_csv)

    if not air_pngs and not scale_csvs:
        if strict_art:
            res.errors.append("开启了 --strict-art，但未找到 art/pixel/stage4b/E-*-air.png 或 metrics/scale.csv")
            res.passed = False
        else:
            res.details.append("当前目录不存在 art/pixel/stage4b/E-*-air.png 或 metrics/scale.csv，按规则条件跳过像素资产项")
            res.passed = True
        return res

    csv_baselines: Dict[str, float] = {}

    for csv_path in scale_csvs:
        try:
            with csv_path.open("r", encoding="utf-8-sig", newline="") as fh:
                reader = csv.DictReader(fh)
                rows = list(reader)
        except Exception as exc:
            res.errors.append(f"读取 {csv_path} 失败: {exc}")
            continue

        if not rows:
            res.errors.append(f"{safe_relpath(csv_path, root)} 为空表")
            continue

        air_cells_by_sheet: Dict[str, List[int]] = {}
        checked_csv_rows = 0

        for row in rows:
            norm = {str(k).strip().lower(): str(v).strip() for k, v in row.items() if k is not None and v is not None}
            name_val = (
                norm.get("atlas")
                or norm.get("sheet")
                or norm.get("file")
                or norm.get("id")
                or norm.get("name")
                or norm.get("asset")
                or ""
            )
            m_char = re.search(r"E-([A-Za-z0-9_]+)-(idle|stand|base|ground|air)", name_val, re.I)
            char_key = m_char.group(1) if m_char else norm.get("profile", norm.get("character", ""))
            for bk in ("baseline", "stand_height", "idle_height", "ref_height", "base_height", "target_height", "stand_px"):
                if bk in norm and norm[bk]:
                    bval = parse_finite_float(norm[bk])
                    if bval is not None and bval > 0 and char_key:
                        csv_baselines[char_key] = bval
            if m_char and m_char.group(2).lower() in ("idle", "stand", "base"):
                for hk in ("height", "px_height", "bbox_h", "char_height", "pixel_height", "h"):
                    if hk in norm and norm[hk]:
                        hval = parse_finite_float(norm[hk])
                        if hval is not None and hval > 0 and char_key and char_key not in csv_baselines:
                            csv_baselines[char_key] = hval

        for row_idx, row in enumerate(rows, 2):
            norm = {str(k).strip().lower(): str(v).strip() for k, v in row.items() if k is not None and v is not None}
            if "edition" in norm and norm["edition"] and norm["edition"].lower() == "before":
                continue
            ident = " ".join(
                norm.get(k, "") for k in ("atlas", "sheet", "file", "id", "name", "asset", "pose", "state")
            )
            if "air" not in ident.lower():
                continue

            sheet_name = (
                norm.get("atlas")
                or norm.get("sheet")
                or norm.get("file")
                or norm.get("id")
                or norm.get("name")
                or "air_sheet"
            )
            cell_raw = norm.get("cell", norm.get("frame", norm.get("index", "")))
            if cell_raw != "":
                try:
                    c_idx = int(float(cell_raw))
                    air_cells_by_sheet.setdefault(sheet_name, []).append(c_idx)
                except ValueError:
                    c_idx = -1
            else:
                c_idx = -1

            dev_ratio: Optional[float] = None
            for dk in ("deviation", "dev", "error", "delta_ratio", "abs_dev"):
                if dk in norm and norm[dk] != "":
                    val = parse_finite_float(norm[dk])
                    if val is not None:
                        val = abs(val)
                        dev_ratio = val / 100.0 if ("%" in norm[dk] or val > 1.0) else val
                        break

            if dev_ratio is None:
                for pk in ("deviation_pct", "dev_pct", "diff_pct", "delta_pct", "error_pct"):
                    if pk in norm and norm[pk] != "":
                        val = parse_finite_float(norm[pk])
                        if val is not None:
                            dev_ratio = abs(val) / 100.0
                            break

            if dev_ratio is None:
                for rk in ("ratio", "scale_ratio", "height_ratio", "rel_scale"):
                    if rk in norm and norm[rk] != "":
                        rval = parse_finite_float(norm[rk])
                        if rval is not None:
                            if "%" in norm[rk] or rval > 10.0:
                                rval /= 100.0
                            dev_ratio = abs(rval - 1.0)
                            break

            if dev_ratio is None:
                h_val: Optional[float] = None
                b_val: Optional[float] = None
                for hk in ("height", "px_height", "bbox_h", "char_height", "pixel_height", "h"):
                    if hk in norm and norm[hk] != "":
                        h_val = parse_finite_float(norm[hk])
                        break
                for bk in ("baseline", "stand_height", "idle_height", "ref_height", "base_height", "target_height", "stand_px"):
                    if bk in norm and norm[bk] != "":
                        b_val = parse_finite_float(norm[bk])
                        break
                if b_val is None:
                    m_c = re.search(r"E-([A-Za-z0-9_]+)-air", sheet_name, re.I)
                    if m_c and m_c.group(1) in csv_baselines:
                        b_val = csv_baselines[m_c.group(1)]
                if h_val is not None and b_val and b_val > 0:
                    dev_ratio = abs(h_val - b_val) / b_val

            if dev_ratio is None:
                res.errors.append(f"{safe_relpath(csv_path, root)}:{row_idx} ({sheet_name} cell={c_idx}): 无法解析高度偏差字段")
                continue

            checked_csv_rows += 1
            if dev_ratio > 0.050001:
                res.errors.append(
                    f"{safe_relpath(csv_path, root)}:{row_idx}: `{sheet_name}` cell={c_idx} 高度偏差 {dev_ratio * 100:.2f}% > 5.0%！"
                )

        for sheet_name, cell_list in air_cells_by_sheet.items():
            if max(cell_list) == 0:
                res.errors.append(
                    f"{safe_relpath(csv_path, root)}: `{sheet_name}` 仅记录了 cell 0，漏检了后续腾空格 cell 1..6！"
                )

        if checked_csv_rows > 0 and not any(csv_path.name in e for e in res.errors):
            res.details.append(f"{safe_relpath(csv_path, root)}: 已核查 {checked_csv_rows} 条腾空格指标记录，偏差均 <= 5%")

    grid_hints = _load_stage4b_grid_hints(stage4b_dir, root) if stage4b_dir.is_dir() else {}
    for png_path in air_pngs:
        m = re.match(r"^E-(.+)-air\.png$", png_path.name, re.I)
        char_id = m.group(1) if m else png_path.stem
        try:
            w, h, alpha = decode_png_alpha(png_path)
        except Exception as exc:
            res.errors.append(f"解码 {safe_relpath(png_path, root)} 失败: {exc}")
            continue

        cols, rows, _, _ = infer_atlas_grid(w, h, grid_hints.get(png_path.stem))
        cell_stats = measure_cells_bbox_heights(w, h, alpha, cols, rows)
        non_empty = [(c_idx, px_h, op) for c_idx, px_h, op in cell_stats if px_h > 0 and op >= 16]

        if len(non_empty) < 2:
            res.errors.append(
                f"{safe_relpath(png_path, root)} ({w}x{h}, {cols}x{rows}): 有效非空腾空格仅 {len(non_empty)} 个，无法覆盖多格跳跃动作！"
            )
            continue

        last_active_idx = non_empty[-1][0]
        active_indices = {c_idx for c_idx, _, _ in non_empty}
        missing_mid = [idx_m for idx_m in range(last_active_idx + 1) if idx_m not in active_indices]
        if missing_mid:
            res.errors.append(f"{safe_relpath(png_path, root)}: 腾空图集中间格 {missing_mid} 完全空白丢失像素！")

        baseline_px, baseline_src = _resolve_standing_baseline_px(char_id, stage4b_dir, grid_hints, csv_baselines)
        if baseline_px is None or baseline_px <= 0:
            baseline_px = float(non_empty[0][1])
            baseline_src = f"{png_path.name}#cell0={baseline_px:.0f}px(同表回退基准)"

        max_dev = 0.0
        for c_idx, px_h, _ in non_empty:
            dev = abs(float(px_h) - baseline_px) / baseline_px
            max_dev = max(max_dev, dev)
            if dev > 0.050001:
                res.errors.append(
                    f"{safe_relpath(png_path, root)} cell {c_idx} 人物像素高度缩水/超差: {px_h}px vs 基准 {baseline_src} "
                    f"(偏差 {dev * 100:.2f}% > 5.0%)"
                )

        if not any(png_path.name in e for e in res.errors):
            heights_str = ", ".join(f"c{c}:{ph}px" for c, ph, _ in non_empty)
            res.details.append(
                f"{png_path.name}: 全 {len(non_empty)} 格 [{heights_str}] vs {baseline_src} 最大偏差 {max_dev * 100:.2f}% <= 5%"
            )

    res.passed = len(res.errors) == 0
    return res


def gate_7_camera_constant_fov(root: Path, logs: Sequence[Path]) -> GateResult:
    title = "camera_rig.gd 恒定视野，无跳跃缩放与 punch_zoom 脉冲"
    res = GateResult(7, "5A", title, True)

    cam_path = find_project_file(
        root,
        ("scripts/battle/camera_rig.gd", "scripts/camera_rig.gd", "camera_rig.gd"),
        "camera_rig.gd",
    )
    if cam_path is None:
        res.errors.append("未找到 camera_rig.gd")
        res.passed = False
        return res

    raw_src = read_text(cam_path)
    code_lines = [(idx + 1, strip_gd_comment_keep_strings(ln)) for idx, ln in enumerate(raw_src.splitlines())]

    for lineno, line in code_lines:
        s = line.strip()
        if not s or "punch_zoom" not in s:
            continue
        if re.match(r"^func\s+punch_zoom\s*\(", s):
            colon = _find_header_colon(s)
            if colon >= 0:
                inline = s[colon + 1 :].strip()
                if inline and inline not in ("pass", "return") and not re.fullmatch(r"punch_zoom\s*=\s*0(\.0+)?", inline):
                    res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: punch_zoom 函数仍有非空脉冲实现 `{s}`")
            continue
        if re.search(r"\bpunch_zoom\s*(\+=|-=|\*=)", s):
            res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: 严禁累积修改 punch_zoom 脉冲 `{s}`")
            continue
        m_assign = re.search(r"(?:var\s+)?\bpunch_zoom\b\s*(?::\s*float\s*)?:?=\s*(.+)$", s)
        if m_assign:
            rhs = m_assign.group(1).strip()
            if not re.fullmatch(r"0+(\.0+)?", rhs):
                res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: punch_zoom 被赋予非零脉冲值 `{s}`")

    pz_fn = extract_gd_function(raw_src, "punch_zoom")
    if pz_fn is not None:
        _, pz_body = pz_fn
        for lineno, line in pz_body:
            s = line.strip()
            if s in ("pass", "return") or re.fullmatch(r"punch_zoom\s*=\s*0(\.0+)?", s):
                continue
            res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: func punch_zoom 内部未彻底清空脉冲逻辑 `{s}`")

    for lineno, line in code_lines:
        s = line.strip()
        if not s:
            continue
        if re.search(r"\b(zoom|zoom_factor|target_zoom|current_zoom)\b\s*(?::\s*float\s*)?:?=|\b(zoom|zoom_factor)\s*(\+=|-=|\*=)", s):
            if re.search(r"\b(jump_zoom|air_zoom|vertical_zoom|airborne|vy|min_y|max_y|height_zoom)\b|\.[y]\b", s):
                res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: 视野缩放仍耦合角色跳跃/高度 `{s}`")
            if re.search(r"\b(lerpf|move_toward|smoothstep)\s*\(", s) and not re.search(r"Vector2", s):
                if re.search(r"\b(dist|span|gap|dx|dy|target_zoom|desired_zoom|punch_zoom)\b", s):
                    res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: 镜头存在非恒定动态缩放插值 `{s}`")

        if re.search(r"\b(jump_zoom|air_zoom)\b\s*(?::\s*float\s*)?:?=\s*(?!0+(\.0+)?\b|1(\.0+)?\b)", s):
            res.errors.append(f"{safe_relpath(cam_path, root)}:{lineno}: 检测到非恒定跳跃缩放参数 `{s}`")

    zoom_re = re.compile(r"\bzoom(?:_factor)?\s*=\s*([0-9]+\.[0-9]+)")
    for log_file in logs:
        try:
            vals = [float(m.group(1)) for m in zoom_re.finditer(read_text(log_file))]
            if len(vals) >= 2 and (max(vals) - min(vals)) > 1e-4:
                res.errors.append(
                    f"实机日志 {log_file.name}: zoom_factor 发生波动 [{min(vals):.4f} .. {max(vals):.4f}]，违反恒定视野铁律！"
                )
        except OSError:
            pass

    if not res.errors:
        res.details.append(f"{safe_relpath(cam_path, root)}: 恒定视野校验通过（零跳跃缩放、零 punch_zoom 脉冲）")

    res.passed = len(res.errors) == 0
    return res


def gate_8_berserk_and_form_multipliers(root: Path) -> GateResult:
    title = "lg_berserk_ticks == 480、lg3 (1.28x 攻 / 0.70x 受)、fy2 (0.50 血 / 1.30x 攻 / 1.25x 受)"
    res = GateResult(8, "5A", title, True)

    patch_path = find_project_file(
        root,
        ("data/config/frame-balance-patch.json", "data/frame-balance-patch.json"),
        "frame-balance-patch.json",
    )
    if patch_path is None:
        res.errors.append("未找到 data/config/frame-balance-patch.json")
        res.passed = False
        return res

    try:
        patch = json.loads(read_text(patch_path))
    except Exception as exc:
        res.errors.append(f"解析 {patch_path} 失败: {exc}")
        res.passed = False
        return res

    merged_profiles: Dict[str, Any] = {}
    cp_path = find_project_file(
        root,
        ("data/combat-profiles.json", "data/config/combat-profiles.json"),
        "combat-profiles.json",
    )
    if cp_path is not None:
        try:
            cp_raw = json.loads(read_text(cp_path))
            prof_dict = cp_raw.get("profiles", cp_raw) if isinstance(cp_raw, dict) else {}
            if isinstance(prof_dict, dict):
                merged_profiles = copy.deepcopy(prof_dict)
        except Exception as exc:
            res.errors.append(f"解析 {cp_path} 失败: {exc}")

    cc = patch.get("combat_constants", {}) if isinstance(patch, dict) else {}
    pp = patch.get("profiles_patch", {}) if isinstance(patch, dict) else {}
    if isinstance(pp, dict):
        merged_profiles = deep_merge(merged_profiles, pp)

    berserk = cc.get("lg_berserk_ticks")
    if berserk != 480:
        res.errors.append(f"combat_constants.lg_berserk_ticks = {berserk!r}（必须严格等于 480）")

    lg3_rule = merged_profiles.get("lg3", {}).get("transform_rule", {}) if isinstance(merged_profiles.get("lg3"), dict) else {}
    fy2_rule = merged_profiles.get("fy2", {}).get("transform_rule", {}) if isinstance(merged_profiles.get("fy2"), dict) else {}

    checks = [
        ("lg3.transform_rule.damage_multiplier", lg3_rule.get("damage_multiplier"), 1.28),
        ("lg3.transform_rule.damage_taken_multiplier", lg3_rule.get("damage_taken_multiplier"), 0.70),
        ("fy2.transform_rule.revive_hp", fy2_rule.get("revive_hp"), 0.50),
        ("fy2.transform_rule.damage_multiplier", fy2_rule.get("damage_multiplier"), 1.30),
        ("fy2.transform_rule.damage_taken_multiplier", fy2_rule.get("damage_taken_multiplier"), 1.25),
    ]
    for label, actual, expected in checks:
        if actual is None:
            res.errors.append(f"缺少 `{label}`（期望 {expected:.2f}）")
        elif abs(float(actual) - expected) > 1e-6:
            res.errors.append(f"`{label}` = {actual}（期望 {expected:.2f}）")

    fighter_path = find_project_file(root, ("scripts/battle/fighter.gd", "scripts/fighter.gd", "fighter.gd"), "fighter.gd")
    if fighter_path is not None:
        f_src = read_text(fighter_path)
        for token in ("lg_berserk_ticks", "damage_multiplier", "damage_taken_multiplier", "revive_hp"):
            if token not in f_src:
                res.errors.append(f"{safe_relpath(fighter_path, root)} 未读取 `{token}`，JSON 数值在实机中不会生效！")

    if not res.errors:
        res.details.append(
            "数值与引擎乘区全部就绪: lg_berserk_ticks=480, lg3(1.28x攻/0.70x受), fy2(0.50血/1.30x攻/1.25x受)"
        )

    res.passed = len(res.errors) == 0
    return res


def gate_9_fighter_ai_determinism(root: Path) -> GateResult:
    title = "fighter_ai.gd 纯确定性零污染校验（接口契约 + 零随机/时间源 + 成员变量 100% reset 清零）"
    res = GateResult(9, "5A", title, True)

    ai_path = find_project_file(
        root,
        ("scripts/battle/fighter_ai.gd", "scripts/fighter_ai.gd", "fighter_ai.gd"),
        "fighter_ai.gd",
    )
    if ai_path is None:
        res.errors.append("未找到 scripts/battle/fighter_ai.gd")
        res.passed = False
        return res

    raw_src = read_text(ai_path)
    raw_lines = raw_src.splitlines()

    forbidden_patterns: Tuple[Tuple[str, str], ...] = (
        (r"\brandf\b", "randf 随机调用"),
        (r"\brandi\b", "randi 随机调用"),
        (r"\brandfn\b", "randfn 随机调用"),
        (r"\brandf_range\b", "randf_range 随机调用"),
        (r"\brandi_range\b", "randi_range 随机调用"),
        (r"\brandomize\b", "randomize 全局随机种子污染"),
        (r"\bRandomNumberGenerator\b", "RandomNumberGenerator 实例"),
        (r"\bpick_random\b", "Array.pick_random 非确定性采样"),
        (r"\bshuffle\s*\(", "Array.shuffle 非确定性洗牌"),
        (r"\bTime\b", "Time 系统时钟依赖"),
        (r"\bOS\b", "OS 系统环境依赖"),
        (r"\bPerformance\b", "Performance 帧率性能计数器依赖"),
        (r"\bget_ticks_msec\b|\bget_ticks_usec\b|\bget_unix_time", "实时时钟戳调用"),
        (r"Engine\.get_(process_frames|physics_frames|frames_drawn)", "Engine 渲染帧计数器依赖"),
        (r"\b(FileAccess|DirAccess|Input|ResourceLoader)\b", "外部 IO/全局输入单例污染"),
        (r"\b(get_tree|get_viewport|get_instance_id)\s*\(", "场景树/对象实例 ID 依赖"),
        (r"\bstatic\s+var\b", "static var 跨实例共享可变状态污染"),
    )

    for lineno, raw_ln in enumerate(raw_lines, 1):
        code_ln = strip_gd_comment_and_strings(raw_ln)
        for pat, desc in forbidden_patterns:
            if re.search(pat, code_ln):
                res.errors.append(f"{safe_relpath(ai_path, root)}:{lineno}: 检测到违禁非确定性/污染源 [{desc}]: `{raw_ln.strip()}`")

    reset_fn = extract_gd_function(raw_src, "reset")
    decide_fn = extract_gd_function(raw_src, "decide")
    if reset_fn is None:
        res.errors.append(f"{safe_relpath(ai_path, root)}: 缺少 `func reset()` 接口")
    if decide_fn is None:
        res.errors.append(f"{safe_relpath(ai_path, root)}: 缺少 `func decide(state)` 接口")

    if "rng_roll" not in raw_src or '"tick"' not in raw_src:
        res.errors.append(f"{safe_relpath(ai_path, root)}: 未按确定性契约读取 state[\"rng_roll\"] 与 state[\"tick\"]")

    member_vars: List[str] = []
    for raw_ln in raw_lines:
        code_ln = strip_gd_comment_keep_strings(raw_ln)
        if indent_width(code_ln) == 0:
            m_v = re.match(r"^var\s+([A-Za-z_][A-Za-z0-9_]*)\b", code_ln)
            if m_v:
                member_vars.append(m_v.group(1))

    if reset_fn is not None and member_vars:
        _, reset_body = reset_fn
        reset_assigned: Set[str] = set()
        for _, rline in reset_body:
            m_asg = re.match(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=", rline)
            if m_asg:
                reset_assigned.add(m_asg.group(1))
        unreset = [v for v in member_vars if v not in reset_assigned]
        if unreset:
            res.errors.append(
                f"{safe_relpath(ai_path, root)}: 以下类成员变量未在 reset() 中清零，会导致跨局回放非确定性漂移: {unreset}"
            )

    if not res.errors:
        res.details.append(
            f"{safe_relpath(ai_path, root)}: 纯确定性零污染通过（0 违禁 API，{len(member_vars)}/{len(member_vars)} 成员变量在 reset() 完整清零）"
        )

    res.passed = len(res.errors) == 0
    return res


# ============================================================================
# Stage 5B 六道不可作弊视觉恢宏度与疾奔生态硬门禁（Gate 10..15）
# ============================================================================


def find_fx_metrics_csv(root: Path, explicit_path: Optional[Path] = None) -> Optional[Path]:
    if explicit_path is not None:
        return explicit_path if explicit_path.is_file() else None
    return find_project_file(
        root,
        (
            "metrics/fx-metrics.csv",
            "art/pixel/stage4b/metrics/fx-metrics.csv",
            "reports/metrics/fx-metrics.csv",
            "artifacts/metrics/fx-metrics.csv",
            "refs/fx-metrics.csv",
        ),
        "fx-metrics.csv",
    )


def _load_candidate_fx_rows(
    root: Path,
    explicit_path: Optional[Path],
    errors: List[str],
) -> Tuple[Optional[Path], Dict[str, List[Tuple[int, Dict[str, str]]]]]:
    """加载 fx-metrics.csv 中所有 edition == 'candidate' 的记录，按 case 分组并保留行号。"""
    csv_path = find_fx_metrics_csv(root, explicit_path)
    if csv_path is None:
        errors.append("未找到 metrics/fx-metrics.csv（Stage 5B 视觉面积防缩水质检强制依赖该指标表）")
        return None, {}

    try:
        with csv_path.open("r", encoding="utf-8-sig", newline="") as fh:
            reader = csv.DictReader(fh)
            if not reader.fieldnames:
                errors.append(f"{safe_relpath(csv_path, root)} 缺少 CSV 表头")
                return csv_path, {}
            headers = {h.strip().lower() for h in reader.fieldnames if h}
            required_cols = {"edition", "case", "bbox_peak_width", "bbox_peak_height", "visible_peak_area_pct"}
            missing_cols = sorted(required_cols - headers)
            if missing_cols:
                errors.append(f"{safe_relpath(csv_path, root)} 缺少必需列: {missing_cols}")
                return csv_path, {}

            grouped: Dict[str, List[Tuple[int, Dict[str, str]]]] = {}
            candidate_total = 0
            for row_idx, row in enumerate(reader, 2):
                norm = {str(k).strip().lower(): str(v).strip() for k, v in row.items() if k is not None and v is not None}
                edition = norm.get("edition", "").lower()
                if edition != "candidate":
                    continue
                candidate_total += 1
                case_id = norm.get("case", "")
                if not case_id:
                    continue
                grouped.setdefault(case_id, []).append((row_idx, norm))

            if candidate_total == 0:
                errors.append(f"{safe_relpath(csv_path, root)} 中不存在任何 edition == 'candidate' 的实测记录")
            return csv_path, grouped
    except Exception as exc:
        errors.append(f"读取 {safe_relpath(csv_path, root)} 失败: {exc}")
        return csv_path, {}


def _check_fx_case_thresholds(
    res: GateResult,
    root: Path,
    csv_path: Optional[Path],
    grouped: Dict[str, List[Tuple[int, Dict[str, str]]]],
    case_id: str,
    min_area_pct: Optional[float] = None,
    min_width: Optional[float] = None,
    min_height: Optional[float] = None,
) -> None:
    if csv_path is None or res.errors:
        return
    rel = safe_relpath(csv_path, root)
    entries = grouped.get(case_id, [])
    if not entries:
        res.errors.append(f"{rel}: 缺失 edition=='candidate' 的 `{case_id}` 实测记录（不可作弊拦截）")
        return

    for row_idx, norm in entries:
        samples = parse_finite_float(norm.get("samples"))
        area = parse_finite_float(norm.get("visible_peak_area_pct"))
        width = parse_finite_float(norm.get("bbox_peak_width"))
        height = parse_finite_float(norm.get("bbox_peak_height"))

        if samples is not None and samples <= 0:
            res.errors.append(f"{rel}:{row_idx} ({case_id}): samples={samples} <= 0，疑似空采样伪造数据")
        if area is None or width is None or height is None:
            res.errors.append(
                f"{rel}:{row_idx} ({case_id}): 指标字段存在缺失或非有限数值 "
                f"(visible_peak_area_pct={norm.get('visible_peak_area_pct')!r}, "
                f"bbox_peak_width={norm.get('bbox_peak_width')!r}, "
                f"bbox_peak_height={norm.get('bbox_peak_height')!r})"
            )
            continue

        if width <= 0 or height <= 0 or area <= 0:
            res.errors.append(
                f"{rel}:{row_idx} ({case_id}): 实测几何面积/尺寸非正 (area={area:.2f}%, w={width:.0f}, h={height:.0f})"
            )
            continue

        row_failed = False
        if min_area_pct is not None and area < min_area_pct:
            res.errors.append(
                f"{rel}:{row_idx} ({case_id}): visible_peak_area_pct={area:.2f}% < {min_area_pct:.1f}%（特效面积缩水拦截！）"
            )
            row_failed = True
        if min_width is not None and width < min_width:
            res.errors.append(
                f"{rel}:{row_idx} ({case_id}): bbox_peak_width={width:.0f}px < {min_width:.0f}px（特效宽度缩水拦截！）"
            )
            row_failed = True
        if min_height is not None and height < min_height:
            res.errors.append(
                f"{rel}:{row_idx} ({case_id}): bbox_peak_height={height:.0f}px < {min_height:.0f}px（特效高度缩水拦截！）"
            )
            row_failed = True

        if not row_failed:
            res.details.append(
                f"{rel}:{row_idx} candidate/{case_id}: visible_peak_area_pct={area:.2f}%, "
                f"bbox={width:.0f}x{height:.0f}px 通过恢宏度硬门禁"
            )


def gate_10_no_blue_ripple_fy_si(root: Path, fx_csv: Optional[Path] = None) -> GateResult:
    title = (
        f"[5B-1] No Blue-Ripple fy-SI: candidate fy-SI-hit "
        f"visible_peak_area_pct >= {FY_SI_MIN_AREA_PCT:.1f}% & bbox >= {FY_SI_MIN_WIDTH:.0f}x{FY_SI_MIN_HEIGHT:.0f}"
    )
    res = GateResult(10, "5B", title, True)
    csv_path, grouped = _load_candidate_fx_rows(root, fx_csv, res.errors)
    _check_fx_case_thresholds(
        res,
        root,
        csv_path,
        grouped,
        case_id="fy-SI-hit",
        min_area_pct=FY_SI_MIN_AREA_PCT,
        min_width=FY_SI_MIN_WIDTH,
        min_height=FY_SI_MIN_HEIGHT,
    )
    res.passed = len(res.errors) == 0
    return res


def gate_11_grand_lg_i_dragon_hammer(root: Path, fx_csv: Optional[Path] = None) -> GateResult:
    title = (
        f"[5B-2] Grand lg-I (撼世龙锤): candidate lg-I-hit 存在且 "
        f"visible_peak_area_pct >= {LG_I_MIN_AREA_PCT:.1f}% & bbox >= {LG_I_MIN_WIDTH:.0f}x{LG_I_MIN_HEIGHT:.0f}"
    )
    res = GateResult(11, "5B", title, True)
    csv_path, grouped = _load_candidate_fx_rows(root, fx_csv, res.errors)
    _check_fx_case_thresholds(
        res,
        root,
        csv_path,
        grouped,
        case_id="lg-I-hit",
        min_area_pct=LG_I_MIN_AREA_PCT,
        min_width=LG_I_MIN_WIDTH,
        min_height=LG_I_MIN_HEIGHT,
    )
    res.passed = len(res.errors) == 0
    return res


def gate_12_grand_lg_wi_dragon_roar(root: Path, fx_csv: Optional[Path] = None) -> GateResult:
    title = f"[5B-3] Grand lg-WI (龙啸波): candidate lg-WI-hit bbox_peak_width >= {LG_WI_MIN_WIDTH:.0f}"
    res = GateResult(12, "5B", title, True)
    csv_path, grouped = _load_candidate_fx_rows(root, fx_csv, res.errors)
    _check_fx_case_thresholds(
        res,
        root,
        csv_path,
        grouped,
        case_id="lg-WI-hit",
        min_width=LG_WI_MIN_WIDTH,
    )
    res.passed = len(res.errors) == 0
    return res


def _extract_profile_from_scale_row(norm: Dict[str, str], sheet_val: str) -> str:
    for pk in ("profile", "profile_id", "character", "char", "hero", "fighter"):
        val = norm.get(pk, "").strip().lower()
        if val in ALL_PROFILES:
            return val
    m_e = re.search(r"[EC]-([A-Za-z0-9_]+)-", sheet_val, re.I)
    if m_e and m_e.group(1).lower() in ALL_PROFILES:
        return m_e.group(1).lower()
    return norm.get("profile", norm.get("profile_id", "")).strip().lower()


def _extract_sheet_ref_from_scale_row(norm: Dict[str, str]) -> str:
    parts: List[str] = []
    for sk in ("sheet", "sheet_path", "atlas", "asset", "texture", "path", "file", "source", "sprite", "anim_path", "clip"):
        v = norm.get(sk, "").strip()
        if v:
            parts.append(v)
    return " | ".join(parts)


def gate_13_zero_stiff_walk_fallback(root: Path, explicit_scale_csv: Optional[Path] = None) -> GateResult:
    title = (
        f'[5B-4] Zero Stiff C-*-walk Fallback: metrics/scale.csv 全 5 形态 pose="{WALK_POSE_NAME}" '
        f"必用 stage4b/E-*-run 且 ground_velocity_world >= {MIN_GROUND_VELOCITY_WORLD:.1f}"
    )
    res = GateResult(13, "5B", title, True)

    scale_csvs = find_scale_csv_paths(root, explicit_scale_csv)
    if not scale_csvs:
        res.errors.append("未找到 metrics/scale.csv（Stage 5B 禁止静默跳过疾奔动画与移速验收）")
        res.passed = False
        return res

    csv_path = scale_csvs[0]
    rel = safe_relpath(csv_path, root)
    try:
        with csv_path.open("r", encoding="utf-8-sig", newline="") as fh:
            reader = csv.DictReader(fh)
            if not reader.fieldnames:
                res.errors.append(f"{rel} 缺少 CSV 表头")
                res.passed = False
                return res
            raw_rows = list(reader)
    except Exception as exc:
        res.errors.append(f"读取 {rel} 失败: {exc}")
        res.passed = False
        return res

    if not raw_rows:
        res.errors.append(f"{rel} 为空表")
        res.passed = False
        return res

    norm_rows: List[Tuple[int, Dict[str, str]]] = [
        (idx, {str(k).strip().lower(): str(v).strip() for k, v in row.items() if k is not None and v is not None})
        for idx, row in enumerate(raw_rows, 2)
    ]

    has_edition_col = any("edition" in r and r["edition"] != "" for _, r in norm_rows)
    if has_edition_col:
        candidate_rows = [(idx, r) for idx, r in norm_rows if r.get("edition", "").lower() == "candidate"]
        if not candidate_rows:
            res.errors.append(f"{rel} 含 edition 列但没有任何 edition == 'candidate' 记录")
            res.passed = False
            return res
        target_rows = candidate_rows
    else:
        target_rows = norm_rows

    walk_rows_by_profile: Dict[str, List[Tuple[int, Dict[str, str]]]] = {pid: [] for pid in ALL_PROFILES}
    stiff_walk_re = re.compile(r"stage3c[/\\]C-[A-Za-z0-9_]+-walk|\bC-[A-Za-z0-9_]+-walk\b", re.I)

    for row_idx, norm in target_rows:
        pose_val = (
            norm.get("pose")
            or norm.get("action")
            or norm.get("state")
            or norm.get("slot")
            or norm.get("anim")
            or ""
        ).strip()
        if pose_val != WALK_POSE_NAME:
            continue

        sheet_ref = _extract_sheet_ref_from_scale_row(norm)
        pid = _extract_profile_from_scale_row(norm, sheet_ref)
        if pid in walk_rows_by_profile:
            walk_rows_by_profile[pid].append((row_idx, norm))

        # 只要 pose=="走" 出现任何 C-*-walk 立即判败（哪怕是额外行）
        row_blob = " ".join(norm.values())
        if stiff_walk_re.search(row_blob):
            res.errors.append(
                f'{rel}:{row_idx} (profile={pid or "?"}, pose="{WALK_POSE_NAME}"): '
                f"检测到严禁回退的僵硬旧走路图集 `stage3c/C-*-walk`（{sheet_ref or row_blob}）！"
            )

    for pid in ALL_PROFILES:
        entries = walk_rows_by_profile[pid]
        if not entries:
            res.errors.append(f'{rel}: 缺少形态 `{pid}` 在 pose="{WALK_POSE_NAME}" 的实测记录')
            continue

        expected_run_re = re.compile(rf"stage4b[/\\]E-{re.escape(pid)}-run(?:\.png)?(?:\b|$)", re.I)
        for row_idx, norm in entries:
            sheet_ref = _extract_sheet_ref_from_scale_row(norm)
            if not expected_run_re.search(sheet_ref):
                res.errors.append(
                    f'{rel}:{row_idx} ({pid}, pose="{WALK_POSE_NAME}"): 未使用 `stage4b/E-{pid}-run`（当前={sheet_ref!r}）'
                )

            vel_raw = norm.get("ground_velocity_world")
            if vel_raw is None or vel_raw == "":
                res.errors.append(
                    f'{rel}:{row_idx} ({pid}, pose="{WALK_POSE_NAME}"): 缺少 `ground_velocity_world` 字段'
                )
            else:
                vel = parse_finite_float(vel_raw)
                if vel is None:
                    res.errors.append(
                        f'{rel}:{row_idx} ({pid}, pose="{WALK_POSE_NAME}"): `ground_velocity_world` 非有效数值 ({vel_raw!r})'
                    )
                elif vel < MIN_GROUND_VELOCITY_WORLD:
                    res.errors.append(
                        f'{rel}:{row_idx} ({pid}, pose="{WALK_POSE_NAME}"): ground_velocity_world={vel:.2f} < {MIN_GROUND_VELOCITY_WORLD:.1f}（疾奔移速不达标！）'
                    )

        if not any(f"({pid}," in e or f"`{pid}`" in e for e in res.errors):
            sample_vel = parse_finite_float(entries[0][1].get("ground_velocity_world")) or 0.0
            res.details.append(
                f'{rel}: {pid} pose="{WALK_POSE_NAME}" -> stage4b/E-{pid}-run, ground_velocity_world={sample_vel:.2f} >= {MIN_GROUND_VELOCITY_WORLD:.1f}'
            )

    res.passed = len(res.errors) == 0
    return res


def _parse_wh_pair(val: Any) -> Optional[Tuple[int, int]]:
    if isinstance(val, (list, tuple)) and len(val) >= 2:
        w = parse_finite_float(val[0])
        h = parse_finite_float(val[1])
        if w is not None and h is not None:
            return int(w), int(h)
    elif isinstance(val, dict):
        w = parse_finite_float(val.get("w", val.get("width", val.get("x"))))
        h = parse_finite_float(val.get("h", val.get("height", val.get("y"))))
        if w is not None and h is not None:
            return int(w), int(h)
    elif isinstance(val, str):
        m = re.match(r"^\s*(\d+)\s*[xX×,]\s*(\d+)\s*$", val)
        if m:
            return int(m.group(1)), int(m.group(2))
    elif isinstance(val, (int, float)) and not isinstance(val, bool) and math.isfinite(val):
        iv = int(val)
        return iv, iv
    return None


def _collect_key_occurrences(obj: Any, target_key: str, path_prefix: str = "$") -> List[Tuple[str, Any]]:
    hits: List[Tuple[str, Any]] = []
    if isinstance(obj, dict):
        for k, v in obj.items():
            cur_path = f"{path_prefix}.{k}"
            if str(k) == target_key:
                hits.append((cur_path, v))
            hits.extend(_collect_key_occurrences(v, target_key, cur_path))
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            hits.extend(_collect_key_occurrences(item, target_key, f"{path_prefix}[{idx}]"))
    return hits


def _extract_entry_resolution(entry: Any) -> Optional[Tuple[int, int]]:
    if isinstance(entry, dict):
        for key in ("cell", "cell_size", "runtime_cell", "frame_size", "size", "resolution", "dim", "dimensions"):
            if key in entry:
                pair = _parse_wh_pair(entry[key])
                if pair is not None:
                    return pair
        w = parse_finite_float(entry.get("width", entry.get("w", entry.get("cell_w", entry.get("frame_w")))))
        h = parse_finite_float(entry.get("height", entry.get("h", entry.get("cell_h", entry.get("frame_h")))))
        if w is not None and h is not None:
            return int(w), int(h)
    return None


def _validate_vfx_mega_registry(
    assets_data: Any,
    assets_rel: str,
    root: Path,
    res: GateResult,
) -> None:
    mega_nodes: List[Tuple[str, Any]] = []

    def _walk(node: Any, path_str: str) -> None:
        if isinstance(node, dict):
            for k, v in node.items():
                cur = f"{path_str}.{k}"
                if str(k).lower() == "vfx_mega" or "vfx_mega" in str(k).lower():
                    mega_nodes.append((cur, v))
                else:
                    _walk(v, cur)
            # 也支持条目内通过 category/tier/group/kind/id 标记 vfx_mega
            tag_vals = " ".join(str(node.get(tk, "")).lower() for tk in ("category", "tier", "group", "kind", "id", "name", "type"))
            if "vfx_mega" in tag_vals:
                mega_nodes.append((path_str, node))
        elif isinstance(node, list):
            for i, item in enumerate(node):
                _walk(item, f"{path_str}[{i}]")

    _walk(assets_data, "$")

    if not mega_nodes:
        res.errors.append(f"{assets_rel}: 未注册 `vfx_mega` (512x512) 巨型特效资产节")
        return

    verified_mega_items = 0
    for path_str, payload in mega_nodes:
        container_res = _extract_entry_resolution(payload)
        sub_items: List[Tuple[str, Any]] = []

        if isinstance(payload, dict):
            # 若 payload 本身是一个资产字典集合（如 {"fy_si": {...}, "lg_i": {...}}）或含 "assets"/"items"/"entries"
            if any(k in payload for k in ("assets", "items", "entries", "files")):
                for list_key in ("assets", "items", "entries", "files"):
                    col = payload.get(list_key)
                    if isinstance(col, dict):
                        for sk, sv in col.items():
                            sub_items.append((f"{path_str}.{list_key}.{sk}", sv))
                    elif isinstance(col, list):
                        for si, sv in enumerate(col):
                            sub_items.append((f"{path_str}.{list_key}[{si}]", sv))
            elif any(isinstance(v, dict) for v in payload.values()):
                for sk, sv in payload.items():
                    if isinstance(sv, dict):
                        sub_items.append((f"{path_str}.{sk}", sv))
            else:
                sub_items.append((path_str, payload))
        elif isinstance(payload, list):
            for si, sv in enumerate(payload):
                sub_items.append((f"{path_str}[{si}]", sv))
        elif isinstance(payload, str):
            sub_items.append((path_str, payload))

        if not sub_items:
            res.errors.append(f"{assets_rel} ({path_str}): `vfx_mega` 为空壳注册表，未包含任何实际资产条目")
            continue

        for item_path, item in sub_items:
            dims = _extract_entry_resolution(item) or container_res
            if dims is None:
                # 兜底：若条目含磁盘 PNG 路径且文件存在，直接读取 PNG IHDR 尺寸
                if isinstance(item, dict):
                    p_str = str(item.get("path", item.get("file", item.get("src", ""))))
                elif isinstance(item, str):
                    p_str = item
                else:
                    p_str = ""
                if p_str:
                    disk_p = (root / p_str.lstrip("/")).resolve()
                    if disk_p.is_file() and disk_p.suffix.lower() == ".png":
                        try:
                            dims = read_png_dimensions(disk_p)
                        except Exception:
                            dims = None

            if dims is None:
                res.errors.append(
                    f"{assets_rel} ({item_path}): `vfx_mega` 资产缺少明确的 512x512 分辨率声明（cell/size/resolution/width+height）"
                )
                continue

            w, h = dims
            if w < MIN_VFX_MEGA_SIZE[0] or h < MIN_VFX_MEGA_SIZE[1]:
                res.errors.append(
                    f"{assets_rel} ({item_path}): `vfx_mega` 资产分辨率为 {w}x{h} < {MIN_VFX_MEGA_SIZE[0]}x{MIN_VFX_MEGA_SIZE[1]}！"
                )
                continue

            # 若资产声明了本地 PNG 路径且磁盘存在，交叉核验真实 PNG 尺寸不为低清图冒充
            if isinstance(item, dict):
                p_str = str(item.get("path", item.get("file", item.get("src", ""))))
                if p_str:
                    disk_p = root / p_str.lstrip("/")
                    if disk_p.is_file() and disk_p.suffix.lower() == ".png":
                        try:
                            rw, rh = read_png_dimensions(disk_p)
                            if rw < MIN_VFX_MEGA_SIZE[0] or rh < MIN_VFX_MEGA_SIZE[1]:
                                res.errors.append(
                                    f"{assets_rel} ({item_path}): 指向的真实 PNG `{p_str}` 仅 {rw}x{rh} < 512x512（拒绝低清伪造）！"
                                )
                                continue
                        except Exception as exc:
                            res.errors.append(f"{assets_rel} ({item_path}): 读取 PNG `{p_str}` 失败: {exc}")
                            continue

            verified_mega_items += 1

    if verified_mega_items == 0 and not res.errors:
        res.errors.append(f"{assets_rel}: 未核验通过任何有效的 `vfx_mega` (512x512) 资产条目")
    elif verified_mega_items > 0 and not any(assets_rel in e for e in res.errors):
        res.details.append(f"{assets_rel}: 已核验 {verified_mega_items} 项 `vfx_mega` (>= 512x512) 巨型特效资产注册")


def gate_14_native_crisp_resolution(
    root: Path,
    explicit_anim_json: Optional[Path] = None,
    explicit_assets_json: Optional[Path] = None,
) -> GateResult:
    title = (
        f"[5B-5] Native Crisp Resolution: stage4b-animation.json runtime_cell >= "
        f"[{MIN_RUNTIME_CELL[0]}, {MIN_RUNTIME_CELL[1]}] 且 stage4b-assets.json 注册 vfx_mega (512x512)"
    )
    res = GateResult(14, "5B", title, True)

    anim_path = (
        explicit_anim_json
        if (explicit_anim_json is not None and explicit_anim_json.is_file())
        else find_project_file(
            root,
            (
                "data/config/stage4b-animation.json",
                "data/stage4b-animation.json",
                "art/pixel/stage4b/stage4b-animation.json",
                "stage4b-animation.json",
            ),
            "stage4b-animation.json",
        )
    )
    assets_path = (
        explicit_assets_json
        if (explicit_assets_json is not None and explicit_assets_json.is_file())
        else find_project_file(
            root,
            (
                "data/config/stage4b-assets.json",
                "data/stage4b-assets.json",
                "art/pixel/stage4b/stage4b-assets.json",
                "stage4b-assets.json",
            ),
            "stage4b-assets.json",
        )
    )

    if anim_path is None:
        res.errors.append("未找到 stage4b-animation.json")
    else:
        anim_rel = safe_relpath(anim_path, root)
        try:
            anim_data = json.loads(read_text(anim_path))
        except Exception as exc:
            res.errors.append(f"解析 {anim_rel} 失败: {exc}")
            anim_data = None

        if anim_data is not None:
            rc_hits = _collect_key_occurrences(anim_data, "runtime_cell")
            if not rc_hits:
                res.errors.append(f"{anim_rel}: 缺少 `runtime_cell` 字段（必须 >= [256, 256]）")
            else:
                ok_cells: List[str] = []
                for path_str, val in rc_hits:
                    pair = _parse_wh_pair(val)
                    if pair is None:
                        res.errors.append(f"{anim_rel} ({path_str}): `runtime_cell` 格式非法: {val!r}")
                        continue
                    w, h = pair
                    if w < MIN_RUNTIME_CELL[0] or h < MIN_RUNTIME_CELL[1]:
                        res.errors.append(
                            f"{anim_rel} ({path_str}): runtime_cell=[{w}, {h}] < [{MIN_RUNTIME_CELL[0]}, {MIN_RUNTIME_CELL[1]}]（禁止低清缩格！）"
                        )
                    else:
                        ok_cells.append(f"{path_str}=[{w},{h}]")
                if ok_cells and not any(anim_rel in e for e in res.errors):
                    res.details.append(f"{anim_rel}: 全部 {len(ok_cells)} 处 runtime_cell >= [256, 256] ({', '.join(ok_cells[:4])})")

    if assets_path is None:
        res.errors.append("未找到 stage4b-assets.json")
    else:
        assets_rel = safe_relpath(assets_path, root)
        try:
            assets_data = json.loads(read_text(assets_path))
        except Exception as exc:
            res.errors.append(f"解析 {assets_rel} 失败: {exc}")
            assets_data = None

        if assets_data is not None:
            _validate_vfx_mega_registry(assets_data, assets_rel, root, res)

    res.passed = len(res.errors) == 0
    return res


def gate_15_stage5a_complete_rollup(stage5a_results: Sequence[GateResult]) -> GateResult:
    title = (
        "[5B-6] All Stage 5A Gates (0 passive Qi, 0 L/J cast leak, full cancel_into, "
        "480 lg_berserk_ticks, 0.50 fy2 revive, <= 5% all-cell airborne height delta)"
    )
    res = GateResult(15, "5B", title, True)
    failed = [r for r in stage5a_results if not r.passed]
    if failed:
        for r in failed:
            res.errors.append(f"Stage 5A Gate {r.gate_id} 未通过: {r.title}")
    else:
        res.details.append(f"全部 {len(stage5a_results)}/{len(stage5a_results)} 道 Stage 5A 硬门禁 100% 通过")
    res.passed = len(res.errors) == 0
    return res


# ============================================================================
# CLI 入口与汇总报告
# ============================================================================


def run_all_gates(
    root: Path,
    log_paths: Sequence[str],
    strict_art: bool = False,
    fx_metrics_path: Optional[Path] = None,
    scale_csv_path: Optional[Path] = None,
    stage4b_anim_path: Optional[Path] = None,
    stage4b_assets_path: Optional[Path] = None,
) -> List[GateResult]:
    logs = find_battle_logs(root, log_paths)
    stage5a_results = [
        gate_1_cast_start_isolation(root, logs),
        gate_2_fallback_vfx_never_swallowed(root),
        gate_3_zero_passive_qi_and_no_ult_attacker_qi(root, logs),
        gate_4_normal_cancel_into_table(root),
        gate_5_dragon_wi_and_lg3_si_9hits(root),
        gate_6_airborne_sprite_all_cells_scale(root, strict_art=strict_art, explicit_scale_csv=scale_csv_path),
        gate_7_camera_constant_fov(root, logs),
        gate_8_berserk_and_form_multipliers(root),
        gate_9_fighter_ai_determinism(root),
    ]
    stage5b_results = [
        gate_10_no_blue_ripple_fy_si(root, fx_csv=fx_metrics_path),
        gate_11_grand_lg_i_dragon_hammer(root, fx_csv=fx_metrics_path),
        gate_12_grand_lg_wi_dragon_roar(root, fx_csv=fx_metrics_path),
        gate_13_zero_stiff_walk_fallback(root, explicit_scale_csv=scale_csv_path),
        gate_14_native_crisp_resolution(
            root,
            explicit_anim_json=stage4b_anim_path,
            explicit_assets_json=stage4b_assets_path,
        ),
        gate_15_stage5a_complete_rollup(stage5a_results),
    ]
    return stage5a_results + stage5b_results


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="《宿命决战·王庭之战（fate-v5）》Stage 5B 视觉恢宏度与疾奔生态硬门禁质检器（9 Stage 5A + 6 Stage 5B）"
    )
    default_root = Path(__file__).resolve().parent.parent if Path(__file__).resolve().parent.name == "tools" else Path.cwd()
    parser.add_argument("--root", type=Path, default=default_root, help="项目根目录路径（默认自动推断仓库根）")
    parser.add_argument("--log", action="append", default=[], help="附加实机对战日志文件或目录路径（可多次传入）")
    parser.add_argument("--strict-art", action="store_true", help="强制要求 art/pixel/stage4b/ 存在 E-*-air.png 或 scale.csv")
    parser.add_argument("--fx-metrics", type=Path, default=None, help="显式指定 metrics/fx-metrics.csv 路径")
    parser.add_argument("--scale-csv", type=Path, default=None, help="显式指定 metrics/scale.csv 路径")
    parser.add_argument("--stage4b-animation", type=Path, default=None, help="显式指定 stage4b-animation.json 路径")
    parser.add_argument("--stage4b-assets", type=Path, default=None, help="显式指定 stage4b-assets.json 路径")
    parser.add_argument("--json", action="store_true", help="以 JSON 格式输出完整审计报告")
    args = parser.parse_args(argv)

    root = args.root.resolve()
    if not root.is_dir():
        print(f"[FATAL] 项目根目录不存在: {root}", file=sys.stderr)
        return 1

    results = run_all_gates(
        root=root,
        log_paths=args.log,
        strict_art=args.strict_art,
        fx_metrics_path=args.fx_metrics.resolve() if args.fx_metrics else None,
        scale_csv_path=args.scale_csv.resolve() if args.scale_csv else None,
        stage4b_anim_path=args.stage4b_animation.resolve() if args.stage4b_animation else None,
        stage4b_assets_path=args.stage4b_assets.resolve() if args.stage4b_assets else None,
    )
    passed_count = sum(1 for r in results if r.passed)
    total_count = len(results)
    all_passed = passed_count == total_count

    if args.json:
        payload = {
            "stage": "stage5b-visual-grandeur",
            "root": str(root),
            "passed": all_passed,
            "score": f"{passed_count}/{total_count}",
            "gates": [
                {
                    "gate": r.gate_id,
                    "stage": r.stage_tag,
                    "title": r.title,
                    "passed": r.passed,
                    "details": r.details,
                    "errors": r.errors,
                }
                for r in results
            ],
        }
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0 if all_passed else 1

    print("=" * 82)
    print("《宿命决战·王庭之战（fate-v5）》Stage 5B 视觉恢宏度与疾奔生态硬门禁质检报告")
    print(f"审计根目录: {root}")
    print("=" * 82)

    for r in results:
        badge = "PASS" if r.passed else "FAIL"
        print(f"[Gate {r.gate_id:02d}/{total_count} | {r.stage_tag}] [{badge}] {r.title}")
        for d in r.details:
            print(f"    + {d}")
        for e in r.errors:
            print(f"    ! {e}")

    print("-" * 82)
    if all_passed:
        print(f"质检结论: {passed_count}/{total_count} 全部通过 (STAGE 5B VISUAL GRANDEUR ALL GATES GREEN)")
        return 0
    else:
        failed_ids = ", ".join(f"Gate {r.gate_id}({r.stage_tag})" for r in results if not r.passed)
        print(f"质检结论: {passed_count}/{total_count} 通过 —— 门禁拦截失败 ({failed_ids})，拒绝放行！", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
