#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
《宿命决战·王庭之战（fate-v5）》Stage 5A 九道硬门禁真机质检器
tools/audit-stage5a-complete.py

零第三方依赖（纯 Python 3 标准库，内置原生 PNG 像素解码器与 GDScript 控制流审计器）。
覆盖静态源码 + 合并后配置表 + 实机运行日志 + Stage 4B 序列帧 PNG 像素高度全格审计。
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


def strip_gd_comment_and_strings(line: str) -> str:
    """剥离 GDScript 单行中的字符串字面量内容与 # 行尾注释，保留语法骨架；同时提供保留字面量版辅助。"""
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
    plte: bytes = b""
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
        elif chunk_type == b"PLTE":
            plte = chunk_data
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
    for tile in (256, 192, 160, 128, 384, 512, 96, 64):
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
# 九道硬门禁实现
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
    res = GateResult(1, title, True)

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

        # 1A: 检查 notify_cast 内部早退守卫
        notify_fn = extract_gd_function(arena_src, "notify_cast")
        notify_guards_dash = False
        notify_guards_normals = False
        if notify_fn is not None:
            _, fn_body = notify_fn
            accum_conds: List[str] = []
            for lineno, line in fn_body:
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
            res.errors.append(f"{arena_path.relative_to(root)}: 未找到 func notify_cast 定义")

        # 1B: 检查 "move": 事件分支中的调用顺序与条件守卫
        lines = [strip_gd_comment_keep_strings(ln) for ln in arena_src.splitlines()]
        move_arm_checked = False
        call_dash_safe = notify_guards_dash
        call_normal_safe = notify_guards_normals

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

                    # 识别 `var normal = e[1] in Fighter.NORMAL_SLOTS` 等布尔局部变量
                    m_var = re.match(r"var\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::[^=]+)?=\s*(.+)$", s)
                    if m_var:
                        vname, vexpr = m_var.group(1), m_var.group(2)
                        _, n_cov = _expr_excludes_dash_and_normals(vexpr, arena_consts)
                        if n_cov:
                            normal_aliases.add(vname)

                    # 识别 `if e[1] == "瞬步": ... continue`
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
                                f"{arena_path.relative_to(root)}:{j + 1}: \"瞬步\" 未被拦截即可触发 `{s}`（实机按 L 误发远程飞剑根因）"
                            )
                        if not this_normal_safe:
                            res.errors.append(
                                f"{arena_path.relative_to(root)}:{j + 1}: NORMAL_SLOTS 普攻未被拦截即可触发 `{s}`（实机按 J 误发远程飞剑根因）"
                            )
                        call_dash_safe = this_dash_safe
                        call_normal_safe = this_normal_safe

        if not move_arm_checked and not (notify_guards_dash and notify_guards_normals):
            res.errors.append(f"{arena_path.relative_to(root)}: 未检测到安全的 \"move\" 分发守卫与 notify_cast 守卫")
        elif not res.errors:
            res.details.append(f"{arena_path.relative_to(root)}: 瞬步与 NORMAL_SLOTS 已彻底隔离于 notify_cast/on_cast_start 之外")

    if vfx_path is None:
        res.errors.append("未找到 vfx_renderer.gd（需验证 on_cast_start 对普攻/瞬步的显式早退）")
    else:
        vfx_src = read_text(vfx_path)
        vfx_consts = extract_gd_const_string_sets(vfx_src)
        cast_fn = extract_gd_function(vfx_src, "on_cast_start")
        if cast_fn is None:
            res.errors.append(f"{vfx_path.relative_to(root)}: 未找到 func on_cast_start 定义")
        else:
            fn_line, fn_body = cast_fn
            vfx_dash_early = False
            vfx_normal_early = False
            var_exprs: Dict[str, str] = {}
            guard_stack: List[Tuple[int, str]] = []

            for lineno, line in fn_body:
                cur_ind = indent_width(line)
                guard_stack = [(gi, gc) for (gi, gc) in guard_stack if gi < cur_ind]
                s = line.strip()

                # 若已经遇到实际生成粒子/飞剑/队列写入语句仍未完成早退，则终止早退扫描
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
                res.errors.append(f"{vfx_path.relative_to(root)}:{fn_line}: on_cast_start 缺少针对 \"瞬步\" 的显式 return 早退")
            if not vfx_normal_early:
                res.errors.append(f"{vfx_path.relative_to(root)}:{fn_line}: on_cast_start 缺少针对普攻 NORMAL_SLOTS 的显式 return 早退")
            if vfx_dash_early and vfx_normal_early:
                res.details.append(f"{vfx_path.relative_to(root)}:{fn_line}: on_cast_start 已具备普攻与瞬步显式早退守卫")

    # 1C: 实机日志交叉核验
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
                if kw in ("elif", "else") and not chain.branches:
                    break
                rest = mh.group(2).strip()
                # 处理单行 `if cond: stmt`（谨慎区分 GDScript `:=` 类型推导）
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
    # 复合与/或表达式求值
    if " and " in c:
        parts = [ _eval_vfx_flow_cond(p, env) for p in c.split(" and ") ]
        if any(p is False for p in parts):
            return False
        if all(p is True for p in parts):
            return True
        return None
    if " or " in c:
        parts = [ _eval_vfx_flow_cond(p, env) for p in c.split(" or ") ]
        if any(p is True for p in parts):
            return True
        if all(p is False for p in parts):
            return False
        return None
    return None


def _simulate_draw_nodes(nodes: Sequence[_FlowNode], env: Dict[str, bool], calls: Set[str]) -> bool:
    """模拟节点序列执行；返回是否遇到确定性 return。"""
    for node in nodes:
        if node.kind == "stmt":
            for m in re.finditer(r"\b([A-Za-z_][A-Za-z0-9_]*)\s*\(", node.text):
                calls.add(m.group(1))
            if re.match(r"^return\b", node.text):
                return True
        elif node.kind == "if_chain":
            matched_known_true = False
            for kw, cond, body in node.branches:
                val = _eval_vfx_flow_cond(cond, env)
                if val is True:
                    matched_known_true = True
                    if _simulate_draw_nodes(body, env, calls):
                        return True
                    break
                elif val is False:
                    continue
                else:
                    # 未知分支条件（如 stage4_mask）：保守探查子块但不断言其必然 return
                    _simulate_draw_nodes(body, env, calls)
            if matched_known_true:
                continue
    return False


def gate_2_fallback_vfx_never_swallowed(root: Path) -> GateResult:
    title = "fallback_vfx.gd 中 draw_ground_effects() 与 draw_front_effects() 在挂载 plugins.vfx 时必执行"
    res = GateResult(2, title, True)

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
        res.errors.append(f"{fb_path.relative_to(root)}: 未找到 func draw_battle_effects(behind)")
        res.passed = False
        return res

    fn_line, fn_body = fn
    fn_indent = indent_width(src.splitlines()[fn_line - 1])
    flow_nodes, _ = _parse_gd_flow_block(fn_body, 0, fn_indent)

    # 显式检查是否存在 `if arena.plugins.vfx != null: ... elif behind: draw_ground_effects() else: draw_front_effects()` 吞噬结构
    for node in flow_nodes:
        if node.kind == "if_chain" and node.branches:
            first_cond = node.branches[0][1] or ""
            if "plugins.vfx" in first_cond and "!=" in first_cond and len(node.branches) > 1:
                for kw, cond, body in node.branches[1:]:
                    body_txt = " ".join(n.text for n in body if n.kind == "stmt")
                    if "draw_ground_effects" in body_txt or "draw_front_effects" in body_txt:
                        res.errors.append(
                            f"{fb_path.relative_to(root)}:{node.lineno}: draw_ground_effects/draw_front_effects 仍挂在 "
                            f"`if plugins.vfx != null` 的 `{kw}` 分支下，挂载 plugins.vfx 时会被直接吞掉！"
                        )
                        break

    calls_behind: Set[str] = set()
    _simulate_draw_nodes(flow_nodes, {"plugins_vfx": True, "suppress_vfx": False, "behind": True}, calls_behind)
    calls_front: Set[str] = set()
    _simulate_draw_nodes(flow_nodes, {"plugins_vfx": True, "suppress_vfx": False, "behind": False}, calls_front)

    if "draw_ground_effects" not in calls_behind:
        res.errors.append(
            f"{fb_path.relative_to(root)}:{fn_line}: 当 plugins.vfx != null 且 behind == true 时未执行 draw_ground_effects()（龙公地面预警/阵法丢失根因）"
        )
    if "draw_front_effects" not in calls_front:
        res.errors.append(
            f"{fb_path.relative_to(root)}:{fn_line}: 当 plugins.vfx != null 且 behind == false 时未执行 draw_front_effects()（龙公 SI/WI 前景特效丢失根因）"
        )

    if not res.errors:
        res.details.append(
            f"{fb_path.relative_to(root)}:{fn_line}: 挂载 plugins.vfx 时 behind=true 必走 draw_ground_effects()，behind=false 必走 draw_front_effects()"
        )

    res.passed = len(res.errors) == 0
    return res


def gate_3_zero_passive_qi_and_no_ult_attacker_qi(root: Path, logs: Sequence[Path]) -> GateResult:
    title = "fighter.gd 正常对战 passive_qi_per_tick == 0（无自动回气）且必杀命中不给攻击方加气"
    res = GateResult(3, title, True)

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

    # 检查其它规则配置中的 passive_qi_per_tick（若存在则必须 == 0）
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

    # 3A: 审计 advance() 中的被动回气逻辑
    adv_fn = extract_gd_function(f_src, "advance")
    if adv_fn is None:
        res.errors.append(f"{fighter_path.relative_to(root)}: 未找到 func advance(other)")
    else:
        _, adv_body = adv_fn
        found_passive_ref = False
        for lineno, line in adv_body:
            s = line.strip()
            if not re.search(r"\bqi\s*(\+=|=)", s):
                continue
            # 若存在 Stage 4D 硬编码正数回气（如 qi=minf(300,qi+0.5*(...))）直接判败
            if "passive_qi_per_tick" not in s:
                if re.search(r"\bqi\s*\+\s*(0\.[0-9]*[1-9]|[1-9])|\bqi\s*\+=\s*(0\.[0-9]*[1-9]|[1-9])", s):
                    res.errors.append(
                        f"{fighter_path.relative_to(root)}:{lineno}: advance() 仍残留硬编码自动回气 `{s}`"
                    )
            else:
                found_passive_ref = True
                m_def = re.search(r'get\s*\(\s*["\']passive_qi_per_tick["\']\s*,\s*([-+]?[0-9]*\.?[0-9]+)\s*\)', s)
                if m_def:
                    default_qi = float(m_def.group(1))
                    effective_qi = float(patch_constants.get("passive_qi_per_tick", default_qi))
                    if abs(default_qi) > 1e-9 and abs(effective_qi) > 1e-9:
                        res.errors.append(
                            f"{fighter_path.relative_to(root)}:{lineno}: passive_qi_per_tick 默认值 {default_qi} 且未被配置归零"
                        )
                    elif abs(default_qi) > 1e-9:
                        res.errors.append(
                            f"{fighter_path.relative_to(root)}:{lineno}: fighter.gd 中 passive_qi_per_tick 默认值应为 0（当前为 {default_qi}）"
                        )

        if "passive_qi_per_tick" in f_src:
            for m_const in re.finditer(r"\b(?:const|var)\s+passive_qi_per_tick\s*(?::[^=]+)?=\s*([-+]?[0-9]*\.?[0-9]+)", f_src):
                if abs(float(m_const.group(1))) > 1e-9:
                    res.errors.append(f"{fighter_path.relative_to(root)}: passive_qi_per_tick 初始值 {m_const.group(1)} != 0")

        if not any("自动回气" in e or "passive_qi_per_tick" in e for e in res.errors):
            mode_note = "显式 passive_qi_per_tick == 0" if (found_passive_ref or "passive_qi_per_tick" in patch_constants or "passive_qi_per_tick" in f_src) else "advance() 无任何逐帧自动加气语句"
            res.details.append(f"{fighter_path.relative_to(root)}: 正常对战无自动回气校验通过（{mode_note}）")

    # 3B: 审计 take_hit() 中必杀命中不给攻击方 source.qi 加气
    hit_fn = extract_gd_function(f_src, "take_hit")
    if hit_fn is None:
        res.errors.append(f"{fighter_path.relative_to(root)}: 未找到 func take_hit(source, ...)")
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
                        f"{fighter_path.relative_to(root)}:{lineno}: take_hit() 中 `{s}` 未排除必杀槽位（必杀/上必杀/超必杀命中仍会给攻击方回气！）"
                    )

        if source_qi_sites == 0:
            res.details.append(f"{fighter_path.relative_to(root)}:{hit_line}: take_hit() 无攻击方必杀回气路径")
        elif not any("take_hit()" in e for e in res.errors):
            res.details.append(f"{fighter_path.relative_to(root)}:{hit_line}: take_hit() 已严格拦截必杀技给攻击方加气")

    res.passed = len(res.errors) == 0
    return res


def gate_4_normal_cancel_into_table(root: Path) -> GateResult:
    title = 'frame-balance-patch.json 中 砍1..砍4 的 cancel_into 必须包含 "背身","砍技1","砍技2","招3","必杀","上必杀"'
    res = GateResult(4, title, True)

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
            f"{patch_path.relative_to(root)}: 全部 {len(profiles_to_check)} 形态 × 4 段普攻（共 {checked_pairs} 项）cancel_into 均完整包含六大特殊技/必杀及下一段普攻"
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
            loaded_sources.append(str(moves_path.relative_to(root)))
            heroes = mdata.get("heroes") if isinstance(mdata, dict) else None
            raw_lg: Dict[str, Any] = {}
            if isinstance(heroes, list) and len(heroes) > 1 and isinstance(heroes[1], dict):
                raw_lg = heroes[1].get("moves", heroes[1])
            elif isinstance(mdata, dict) and isinstance(mdata.get("lg"), dict):
                raw_lg = mdata["lg"]
            for slot, mv in raw_lg.items():
                if isinstance(mv, dict):
                    norm = copy.deepcopy(mv)
                    # arena.normalize_frames() 规则：base moves.json 帧数 ×2，hit_frames 映射 n*2-1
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
            loaded_sources.append(str(cp_path.relative_to(root)))
            prof_root = cp_data.get("profiles", cp_data) if isinstance(cp_data, dict) else {}
            if isinstance(prof_root, dict):
                for pid in LG_PROFILES:
                    p_entry = prof_root.get(pid, {})
                    if isinstance(p_entry, dict) and isinstance(p_entry.get("moves"), dict):
                        for slot, mv in p_entry["moves"].items():
                            if isinstance(mv, dict):
                                profiles_moves[pid][slot] = deep_merge(profiles_moves[pid].get(slot, {}), mv)
                                # combat-profiles.json 的 hit_frames 覆盖（不 merge 旧列表，直接替换，同 GDScript Dictionary.merge(..., true)）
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
            loaded_sources.append(str(patch_path.relative_to(root)))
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
    res = GateResult(5, title, True)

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

    # 5A: 核查 lg.wi / lg2.wi / lg3.wi ("上必杀") 全部存在且具备完整可执行字段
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
            res.errors.append(f"`{mid}` 不可执行: frames={frames} <= 0（fighter.backing_label/advance_move 会直接拒绝执行）")
        if not hit_frames:
            res.errors.append(f"`{mid}` 不可执行: hit_frames 为空，无法产生任何打击帧")
        elif any(h < 1 or h > frames for h in hit_frames if frames > 0):
            res.errors.append(f"`{mid}` 打击帧越界: hit_frames={hit_frames}, frames={frames}")
        if damage <= 0:
            res.errors.append(f"`{mid}` 缺少有效伤害数值 (damage={damage})")
        if style in ("", "noop", "noopSkill", "none", "disabled"):
            res.errors.append(f"`{mid}` style='{style}' 为空壳/禁用态，不可执行")
        elif arena_src:
            if f'"{style}"' not in arena_src and f"'{style}'" not in arena_src:
                res.errors.append(f"`{mid}` 的 style='{style}' 在 {arena_path.name} 中无对应分发实现")
            if style == "profile_action" and behavior:
                if f'"{behavior}"' not in arena_src and f"'{behavior}'" not in arena_src:
                    res.errors.append(f"`{mid}` 的 behavior='{behavior}' 在 {arena_path.name} 中无对应分发实现")

        if not any(mid in e for e in res.errors):
            res.details.append(f"{mid}: frames={frames}, hit_frames={hit_frames}, style={style or behavior}, damage={damage:g} 可执行")

    # 5B: 核查 lg3.si（三气归来 / lg3 的 "超必杀"）为 9 段连续命中
    lg3_si = _resolve_slot_or_move_id(merged_moves.get("lg3", {}), "超必杀", "lg3.si")
    if not lg3_si:
        res.errors.append("缺少 `lg3.si`（lg3 的 `超必杀` 槽位不存在）")
    else:
        frames = int(lg3_si.get("frames", 0) or 0)
        raw_hits = lg3_si.get("hit_frames", [])
        hits = [int(h) for h in raw_hits] if isinstance(raw_hits, list) else []
        damage = float(lg3_si.get("damage", lg3_si.get("power", 0)) or 0)
        style = str(lg3_si.get("style", ""))
        behavior = str(lg3_si.get("behavior", ""))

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
                # fighter.gd 默认受击 invul=4；若间隔 <4 且无多段超必杀免无敌处理，会吞段
                if re.search(r"\binvul\s*=\s*4\b", f_txt) and "lg3.si" not in f_txt and "multi_hit" not in f_txt and "hit_invul" not in lg3_si:
                    res.errors.append(
                        f"`lg3.si` 相邻打击帧最小间隔为 {min_gap} 帧 (<4)，会被 fighter.gd 的受击 invul=4 吞掉后续段数: {hits}"
                    )

        # 防护 Stage 4D pillar 分支内硬编码 4 元素数组越界崩溃：`[124,176,218,264][index]`
        if style == "pillar" and arena_src:
            m_pillar = re.search(r'["\']pillar["\']\s*:(.*?)(?:\n\s*return\b|\n\t\t["\'][A-Za-z0-9_]+["\']\s*:)', arena_src, re.S)
            pillar_block = m_pillar.group(1) if m_pillar else ""
            for m_arr in re.finditer(r"\[([^\[\]]+)\]\s*\[\s*index\s*\]", pillar_block):
                elem_cnt = len([x for x in m_arr.group(1).split(",") if x.strip()])
                if elem_cnt < 9:
                    res.errors.append(
                        f"`lg3.si` 使用 style='pillar'（9 段），但 {arena_path.name} 的 pillar 分支存在长度为 {elem_cnt} 的 `[...][index]` 直接下标访问，第 {elem_cnt + 1} 段会越界崩溃！"
                    )
                    break

        if not any("lg3.si" in e for e in res.errors):
            res.details.append(f"lg3.si（{lg3_si.get('name', '三气归来')}）: 9 段连续命中校验通过 hit_frames={hits}, frames={frames}")

    res.passed = len(res.errors) == 0
    return res


def _load_stage4b_grid_hints(stage4b_dir: Path, root: Path) -> Dict[str, Tuple[int, int]]:
    hints: Dict[str, Tuple[int, int]] = {}
    candidate_jsons = list(stage4b_dir.glob("*.json"))
    for extra in ("data/config/stage4b.json", "data/stage4b.json", "data/config/stage4b-atlases.json"):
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
    """为 `E-<char_id>-air.png` 寻找站立基准像素高度（优先同角色站立图集，其次 scale.csv）。"""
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
                # 站立基准取 cell 0（站立首帧）
                return float(non_empty[0]), f"{fname}#cell0={non_empty[0]}px"

    if char_id in csv_baselines and csv_baselines[char_id] > 0:
        return csv_baselines[char_id], f"scale.csv({char_id})={csv_baselines[char_id]:.1f}px"
    return None, ""


def gate_6_airborne_sprite_all_cells_scale(root: Path, strict_art: bool = False) -> GateResult:
    title = "art/pixel/stage4b/ 下 E-*-air.png 与 scale.csv 所有腾空格（含 cell 1..6）像素高度偏差 <= 5%"
    res = GateResult(6, title, True)

    stage4b_dir = root / "art" / "pixel" / "stage4b"
    air_pngs = sorted(stage4b_dir.glob("E-*-air.png")) if stage4b_dir.is_dir() else []

    csv_candidates = [
        stage4b_dir / "metrics" / "scale.csv",
        root / "metrics" / "scale.csv",
        root / "art" / "pixel" / "metrics" / "scale.csv",
    ]
    scale_csvs = [p for p in csv_candidates if p.is_file()]

    if not air_pngs and not scale_csvs:
        if strict_art:
            res.errors.append("开启了 --strict-art，但未找到 art/pixel/stage4b/E-*-air.png 或 metrics/scale.csv")
            res.passed = False
        else:
            res.details.append("当前目录不存在 art/pixel/stage4b/E-*-air.png 或 metrics/scale.csv，按规则条件跳过像素资产项")
            res.passed = True
        return res

    csv_baselines: Dict[str, float] = {}

    # 6A: 核查 metrics/scale.csv（若存在）
    for csv_path in scale_csvs:
        try:
            with csv_path.open("r", encoding="utf-8-sig", newline="") as fh:
                reader = csv.DictReader(fh)
                rows = list(reader)
        except Exception as exc:
            res.errors.append(f"读取 {csv_path} 失败: {exc}")
            continue

        if not rows:
            res.errors.append(f"{csv_path.relative_to(root)} 为空表")
            continue

        air_cells_by_sheet: Dict[str, List[int]] = {}
        checked_csv_rows = 0

        # 第一遍收集站立基准高度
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
                    try:
                        bval = float(norm[bk])
                        if bval > 0 and char_key:
                            csv_baselines[char_key] = bval
                    except ValueError:
                        pass
            if m_char and m_char.group(2).lower() in ("idle", "stand", "base"):
                for hk in ("height", "px_height", "bbox_h", "char_height", "pixel_height", "h"):
                    if hk in norm and norm[hk]:
                        try:
                            hval = float(norm[hk])
                            if hval > 0 and char_key and char_key not in csv_baselines:
                                csv_baselines[char_key] = hval
                        except ValueError:
                            pass

        # 第二遍严格核查所有 air 腾空行
        for row_idx, row in enumerate(rows, 2):
            norm = {str(k).strip().lower(): str(v).strip() for k, v in row.items() if k is not None and v is not None}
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
                    raw_v = norm[dk].replace("%", "").strip()
                    val = abs(float(raw_v))
                    dev_ratio = val / 100.0 if ("%" in norm[dk] or val > 1.0) else val
                    break

            if dev_ratio is None:
                for pk in ("deviation_pct", "dev_pct", "diff_pct", "delta_pct", "error_pct"):
                    if pk in norm and norm[pk] != "":
                        dev_ratio = abs(float(norm[pk].replace("%", "").strip())) / 100.0
                        break

            if dev_ratio is None:
                for rk in ("ratio", "scale_ratio", "height_ratio", "rel_scale"):
                    if rk in norm and norm[rk] != "":
                        rval = float(norm[rk].replace("%", "").strip())
                        if "%" in norm[rk] or rval > 10.0:
                            rval /= 100.0
                        dev_ratio = abs(rval - 1.0)
                        break

            if dev_ratio is None:
                h_val: Optional[float] = None
                b_val: Optional[float] = None
                for hk in ("height", "px_height", "bbox_h", "char_height", "pixel_height", "h"):
                    if hk in norm and norm[hk] != "":
                        h_val = float(norm[hk])
                        break
                for bk in ("baseline", "stand_height", "idle_height", "ref_height", "base_height", "target_height", "stand_px"):
                    if bk in norm and norm[bk] != "":
                        b_val = float(norm[bk])
                        break
                if b_val is None:
                    m_c = re.search(r"E-([A-Za-z0-9_]+)-air", sheet_name, re.I)
                    if m_c and m_c.group(1) in csv_baselines:
                        b_val = csv_baselines[m_c.group(1)]
                if h_val is not None and b_val and b_val > 0:
                    dev_ratio = abs(h_val - b_val) / b_val

            if dev_ratio is None:
                res.errors.append(f"{csv_path.relative_to(root)}:{row_idx} ({sheet_name} cell={c_idx}): 无法解析高度偏差字段")
                continue

            checked_csv_rows += 1
            if dev_ratio > 0.050001:
                res.errors.append(
                    f"{csv_path.relative_to(root)}:{row_idx}: `{sheet_name}` cell={c_idx} 高度偏差 {dev_ratio * 100:.2f}% > 5.0%！"
                )

        for sheet_name, cell_list in air_cells_by_sheet.items():
            if max(cell_list) == 0:
                res.errors.append(
                    f"{csv_path.relative_to(root)}: `{sheet_name}` 仅记录了 cell 0，漏检了后续腾空格 cell 1..6！"
                )

        if checked_csv_rows > 0 and not any(csv_path.name in e for e in res.errors):
            res.details.append(f"{csv_path.relative_to(root)}: 已核查 {checked_csv_rows} 条腾空格指标记录，偏差均 <= 5%")

    # 6B: 直接解码 E-*-air.png 核查每一个腾空格（cell 0..N）像素高度
    grid_hints = _load_stage4b_grid_hints(stage4b_dir, root) if stage4b_dir.is_dir() else {}
    for png_path in air_pngs:
        m = re.match(r"^E-(.+)-air\.png$", png_path.name, re.I)
        char_id = m.group(1) if m else png_path.stem
        try:
            w, h, alpha = decode_png_alpha(png_path)
        except Exception as exc:
            res.errors.append(f"解码 {png_path.relative_to(root)} 失败: {exc}")
            continue

        cols, rows, cell_w, cell_h = infer_atlas_grid(w, h, grid_hints.get(png_path.stem))
        cell_stats = measure_cells_bbox_heights(w, h, alpha, cols, rows)
        non_empty = [(c_idx, px_h, op) for c_idx, px_h, op in cell_stats if px_h > 0 and op >= 16]

        if len(non_empty) < 2:
            res.errors.append(
                f"{png_path.relative_to(root)} ({w}x{h}, {cols}x{rows}): 有效非空腾空格仅 {len(non_empty)} 个，无法覆盖多格跳跃动作！"
            )
            continue

        # 检查中间是否存在空洞格（如 cell 1..5 丢失而 cell 6 存在）
        last_active_idx = non_empty[-1][0]
        active_indices = {c_idx for c_idx, _, _ in non_empty}
        missing_mid = [idx_m for idx_m in range(last_active_idx + 1) if idx_m not in active_indices]
        if missing_mid:
            res.errors.append(f"{png_path.relative_to(root)}: 腾空图集中间格 {missing_mid} 完全空白丢失像素！")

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
                    f"{png_path.relative_to(root)} cell {c_idx} 人物像素高度缩水/超差: {px_h}px vs 基准 {baseline_src} "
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
    res = GateResult(7, title, True)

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

    # 7A: 检查 punch_zoom 是否存在任何非零赋值或累加脉冲（允许 var punch_zoom := 0.0 与空操作 func punch_zoom(...): pass）
    for lineno, line in code_lines:
        s = line.strip()
        if not s or "punch_zoom" not in s:
            continue
        if re.match(r"^func\s+punch_zoom\s*\(", s):
            colon = _find_header_colon(s)
            if colon >= 0:
                inline = s[colon + 1 :].strip()
                if inline and inline not in ("pass", "return") and not re.fullmatch(r"punch_zoom\s*=\s*0(\.0+)?", inline):
                    res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: punch_zoom 函数仍有非空脉冲实现 `{s}`")
            continue
        if re.search(r"\bpunch_zoom\s*(\+=|-=|\*=)", s):
            res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: 严禁累积修改 punch_zoom 脉冲 `{s}`")
            continue
        m_assign = re.search(r"(?:var\s+)?\bpunch_zoom\b\s*(?::\s*float\s*)?:?=\s*(.+)$", s)
        if m_assign:
            rhs = m_assign.group(1).strip()
            if not re.fullmatch(r"0+(\.0+)?", rhs):
                res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: punch_zoom 被赋予非零脉冲值 `{s}`")

    # 检查 func punch_zoom 函数体内部是否有任何有效缩放脉冲语句
    pz_fn = extract_gd_function(raw_src, "punch_zoom")
    if pz_fn is not None:
        _, pz_body = pz_fn
        for lineno, line in pz_body:
            s = line.strip()
            if s in ("pass", "return") or re.fullmatch(r"punch_zoom\s*=\s*0(\.0+)?", s):
                continue
            res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: func punch_zoom 内部未彻底清空脉冲逻辑 `{s}`")

    # 7B: 检查跳跃缩放与动态视野缩放
    for lineno, line in code_lines:
        s = line.strip()
        if not s:
            continue
        # 若对 zoom / zoom_factor / target_zoom 进行赋值，严禁耦合角色跳跃高度 y / vy / air / jump / 间距动态插值
        if re.search(r"\b(zoom|zoom_factor|target_zoom|current_zoom)\b\s*(?::\s*float\s*)?:?=|\b(zoom|zoom_factor)\s*(\+=|-=|\*=)", s):
            if re.search(r"\b(jump_zoom|air_zoom|vertical_zoom|airborne|vy|min_y|max_y|height_zoom)\b|\.[y]\b", s):
                res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: 视野缩放仍耦合角色跳跃/高度 `{s}`")
            if re.search(r"\b(lerpf|move_toward|smoothstep)\s*\(", s) and not re.search(r"Vector2", s):
                # 若 lerpf 的目标并非恒定常量（例如随距离/高度动态求 zoom），判败
                if re.search(r"\b(dist|span|gap|dx|dy|target_zoom|desired_zoom|punch_zoom)\b", s):
                    res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: 镜头存在非恒定动态缩放插值 `{s}`")

        if re.search(r"\b(jump_zoom|air_zoom)\b\s*(?::\s*float\s*)?:?=\s*(?!0+(\.0+)?\b|1(\.0+)?\b)", s):
            res.errors.append(f"{cam_path.relative_to(root)}:{lineno}: 检测到非恒定跳跃缩放参数 `{s}`")

    # 7C: 实机日志 zoom_factor 恒定性复核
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
        res.details.append(f"{cam_path.relative_to(root)}: 恒定视野校验通过（零跳跃缩放、零 punch_zoom 脉冲）")

    res.passed = len(res.errors) == 0
    return res


def gate_8_berserk_and_form_multipliers(root: Path) -> GateResult:
    title = "lg_berserk_ticks == 480、lg3 (1.28x 攻 / 0.70x 受)、fy2 (0.50 血 / 1.30x 攻 / 1.25x 受)"
    res = GateResult(8, title, True)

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

    # 同时合并 combat-profiles.json（若存在）核验最终生效值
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

    # 引擎侧接线校验：防止像 Stage 4C 一样只写进 JSON 而 fighter.gd 未读取乘区
    fighter_path = find_project_file(root, ("scripts/battle/fighter.gd", "scripts/fighter.gd", "fighter.gd"), "fighter.gd")
    if fighter_path is not None:
        f_src = read_text(fighter_path)
        for token in ("lg_berserk_ticks", "damage_multiplier", "damage_taken_multiplier", "revive_hp"):
            if token not in f_src:
                res.errors.append(f"{fighter_path.relative_to(root)} 未读取 `{token}`，JSON 数值在实机中不会生效！")

    if not res.errors:
        res.details.append(
            "数值与引擎乘区全部就绪: lg_berserk_ticks=480, lg3(1.28x攻/0.70x受), fy2(0.50血/1.30x攻/1.25x受)"
        )

    res.passed = len(res.errors) == 0
    return res


def gate_9_fighter_ai_determinism(root: Path) -> GateResult:
    title = "fighter_ai.gd 纯确定性零污染校验（接口契约 + 零随机/时间源 + 成员变量 100% reset 清零）"
    res = GateResult(9, title, True)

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
                res.errors.append(f"{ai_path.relative_to(root)}:{lineno}: 检测到违禁非确定性/污染源 [{desc}]: `{raw_ln.strip()}`")

    reset_fn = extract_gd_function(raw_src, "reset")
    decide_fn = extract_gd_function(raw_src, "decide")
    if reset_fn is None:
        res.errors.append(f"{ai_path.relative_to(root)}: 缺少 `func reset()` 接口")
    if decide_fn is None:
        res.errors.append(f"{ai_path.relative_to(root)}: 缺少 `func decide(state)` 接口")

    if "rng_roll" not in raw_src or '"tick"' not in raw_src:
        res.errors.append(f"{ai_path.relative_to(root)}: 未按确定性契约读取 state[\"rng_roll\"] 与 state[\"tick\"]")

    # 校验所有类级可变 `var` 成员是否 100% 在 `reset()` 中重置，杜绝跨局状态残留污染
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
                f"{ai_path.relative_to(root)}: 以下类成员变量未在 reset() 中清零，会导致跨局回放非确定性漂移: {unreset}"
            )

    if not res.errors:
        res.details.append(
            f"{ai_path.relative_to(root)}: 纯确定性零污染通过（0 违禁 API，{len(member_vars)}/{len(member_vars)} 成员变量在 reset() 完整清零）"
        )

    res.passed = len(res.errors) == 0
    return res


# ============================================================================
# CLI 入口与汇总报告
# ============================================================================


def run_all_gates(root: Path, log_paths: Sequence[str], strict_art: bool = False) -> List[GateResult]:
    logs = find_battle_logs(root, log_paths)
    return [
        gate_1_cast_start_isolation(root, logs),
        gate_2_fallback_vfx_never_swallowed(root),
        gate_3_zero_passive_qi_and_no_ult_attacker_qi(root, logs),
        gate_4_normal_cancel_into_table(root),
        gate_5_dragon_wi_and_lg3_si_9hits(root),
        gate_6_airborne_sprite_all_cells_scale(root, strict_art=strict_art),
        gate_7_camera_constant_fov(root, logs),
        gate_8_berserk_and_form_multipliers(root),
        gate_9_fighter_ai_determinism(root),
    ]


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="《宿命决战·王庭之战（fate-v5）》Stage 5A 九道硬门禁真机质检器"
    )
    default_root = Path(__file__).resolve().parent.parent if Path(__file__).resolve().parent.name == "tools" else Path.cwd()
    parser.add_argument("--root", type=Path, default=default_root, help="项目根目录路径（默认自动推断仓库根）")
    parser.add_argument("--log", action="append", default=[], help="附加实机对战日志文件或目录路径（可多次传入）")
    parser.add_argument("--strict-art", action="store_true", help="强制要求 art/pixel/stage4b/ 存在 E-*-air.png 或 scale.csv")
    parser.add_argument("--json", action="store_true", help="以 JSON 格式输出完整审计报告")
    args = parser.parse_args(argv)

    root = args.root.resolve()
    if not root.is_dir():
        print(f"[FATAL] 项目根目录不存在: {root}", file=sys.stderr)
        return 1

    results = run_all_gates(root, args.log, strict_art=args.strict_art)
    passed_count = sum(1 for r in results if r.passed)
    total_count = len(results)
    all_passed = passed_count == total_count

    if args.json:
        payload = {
            "stage": "stage5a-complete",
            "root": str(root),
            "passed": all_passed,
            "score": f"{passed_count}/{total_count}",
            "gates": [
                {
                    "gate": r.gate_id,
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

    print("=" * 78)
    print(f"《宿命决战·王庭之战（fate-v5）》Stage 5A 真机九道硬门禁质检报告")
    print(f"审计根目录: {root}")
    print("=" * 78)

    for r in results:
        badge = "PASS" if r.passed else "FAIL"
        print(f"[Gate {r.gate_id}/9] [{badge}] {r.title}")
        for d in r.details:
            print(f"    + {d}")
        for e in r.errors:
            print(f"    ! {e}")

    print("-" * 78)
    if all_passed:
        print(f"质检结论: {passed_count}/{total_count} 全部通过 (STAGE 5A ALL GATES GREEN)")
        return 0
    else:
        failed_ids = ", ".join(f"Gate {r.gate_id}" for r in results if not r.passed)
        print(f"质检结论: {passed_count}/{total_count} 通过 —— 门禁拦截失败 ({failed_ids})，拒绝放行！", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
