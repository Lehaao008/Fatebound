#!/usr/bin/env python3
"""把 qa-locomotion.gd 输出的测量 JSON 汇总成人能读的 Markdown 体检表。

用法：
    python tools/metrics-report.py baseline.json              # 单文件体检表
    python tools/metrics-report.py a.json b.json              # 逐项对比表（增量）

约定：
    - 指标定义见 Stage6 任务书 T1「指标定义（之后所有任务都用这一套）」。
    - 指标一律从 scenarios 的逐 tick 记录重算，summary 只用于交叉核对；
      两者不一致时以重算值为准，并在报告里列出差值。
    - 只用标准库；`--png DIR` 额外画图时才需要 matplotlib。
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
import sys
import unicodedata
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

VIEW_W = 800.0
VIEW_H = 600.0

RUN_ACTIONS = ("走", "跑", "run")
FIGHTER_IDS = ("fy", "fy2", "lg", "lg2", "lg3")

CONTRACT_SCENARIOS = (
    "S1_fy",
    "S1_lg",
    "S1_lg3",
    "S2_fy",
    "S2_lg",
    "S3_idle_jump",
    "S3_fwd_jump",
    "S4_sep120",
    "S4_sep300",
    "S4_sep600",
    "S4_sep900",
)

TICK_FIELDS = {
    "tick": (int,),
    "x": (int, float),
    "y": (int, float),
    "action": (str,),
    "key": (str,),
    "cell": (int,),
    "foot": (list, tuple),
    "render_scale": (int, float),
    "visible_height": (int, float),
    "zoom_factor": (int, float),
    "camera": (int, float),
    "camera_y": (int, float),
    "bbox_screen": (list, tuple),
}

# 参考 tick 数：只作为提示，不作为失败条件（T0 采集脚本可能多记 1 tick 的收尾帧）。
EXPECTED_TICKS = {"S1": 360, "S4": 120}

MIN_GROUP = 6  # 对比表里只列 tick 数不少于此值的 (场景, 动作) 分组
SETTLE_TICKS = 10  # M7 稳态：丢弃场景起手的前 N 个 tick（镜头在收敛，不是抖动）

BLOCKS = "▁▂▃▄▅▆▇█"


# --------------------------------------------------------------------------- #
# 读取与契约检查
# --------------------------------------------------------------------------- #


def load_document(path: Path) -> dict:
    with path.open(encoding="utf-8") as stream:
        data = json.load(stream)
    if not isinstance(data, dict):
        raise ValueError(f"{path}: 顶层必须是对象，实际是 {type(data).__name__}")
    return data


@dataclass
class Check:
    name: str
    ok: bool
    detail: str


def check_contract(doc: dict) -> list[Check]:
    checks: list[Check] = []
    meta = doc.get("meta")
    meta_ok = isinstance(meta, dict)
    missing_meta = []
    if meta_ok:
        missing_meta = [k for k in ("commit", "tag", "generated_at") if not isinstance(meta.get(k), str)]
    checks.append(
        Check(
            "meta 三个字段",
            meta_ok and not missing_meta,
            "commit / tag / generated_at 均为字符串" if meta_ok and not missing_meta else f"缺失或类型错误：{missing_meta or 'meta 不是对象'}",
        )
    )

    scenarios = doc.get("scenarios")
    checks.append(Check("scenarios 是对象", isinstance(scenarios, dict), str(type(scenarios).__name__)))

    if isinstance(scenarios, dict):
        missing = [name for name in CONTRACT_SCENARIOS if name not in scenarios]
        checks.append(
            Check(
                "契约场景齐全",
                not missing,
                f"{len(CONTRACT_SCENARIOS) - len(missing)}/{len(CONTRACT_SCENARIOS)} 个场景存在" if not missing else f"缺少：{', '.join(missing)}",
            )
        )
        empty = [name for name, rows in scenarios.items() if not isinstance(rows, list) or not rows]
        checks.append(
            Check(
                "场景非空",
                not empty,
                "全部场景都有 tick 记录" if not empty else f"空场景：{', '.join(empty)}",
            )
        )
        bad_types = [name for name, rows in scenarios.items() if isinstance(rows, list) and any(not isinstance(r, dict) for r in rows)]
        checks.append(
            Check(
                "场景元素为对象",
                not bad_types,
                "每个场景都是对象数组" if not bad_types else f"含非对象元素：{', '.join(bad_types)}",
            )
        )

        field_problems: dict[str, list[str]] = {}
        for name, rows in scenarios.items():
            if not isinstance(rows, list):
                continue
            for rec in rows:
                if not isinstance(rec, dict):
                    continue
                for key, types in TICK_FIELDS.items():
                    if key not in rec:
                        field_problems.setdefault(key, []).append(f"{name} 缺字段")
                    elif not isinstance(rec[key], types) or isinstance(rec[key], bool):
                        field_problems.setdefault(key, []).append(f"{name} 类型错")
                for key, want in (("foot", 2), ("bbox_screen", 4)):
                    value = rec.get(key)
                    if isinstance(value, (list, tuple)) and len(value) != want:
                        field_problems.setdefault(key, []).append(f"{name} 长度错")
        if field_problems:
            detail = "；".join(f"{key}（{len(items)} 处，如 {items[0]}）" for key, items in list(field_problems.items())[:4])
            checks.append(Check("tick 字段完整", False, detail))
        else:
            checks.append(Check("tick 字段完整", True, f"{len(TICK_FIELDS)} 个字段全部存在且类型正确"))

        tick_order_bad = []
        for name, rows in scenarios.items():
            if not isinstance(rows, list):
                continue
            ticks = [r.get("tick") for r in rows if isinstance(r, dict) and isinstance(r.get("tick"), int)]
            if ticks and ticks != sorted(ticks):
                tick_order_bad.append(name)
        checks.append(
            Check(
                "tick 递增",
                not tick_order_bad,
                "每个场景的 tick 单调递增" if not tick_order_bad else f"乱序：{', '.join(tick_order_bad)}",
            )
        )

    summary = doc.get("summary")
    summary_ok = isinstance(summary, dict)
    missing_metrics = []
    if summary_ok:
        missing_metrics = [k for k in ("M1", "M2", "M3", "M4", "M5", "M6", "M7") if k not in summary]
    checks.append(
        Check(
            "summary 七个指标",
            summary_ok and not missing_metrics,
            "M1~M7 齐全" if summary_ok and not missing_metrics else f"缺失：{missing_metrics or 'summary 不是对象'}",
        )
    )
    return checks


# --------------------------------------------------------------------------- #
# 逐 tick 派生量
# --------------------------------------------------------------------------- #


def tick_bbox(rec: dict) -> tuple[float, float, float, float]:
    box = rec.get("bbox_screen") or [0.0, 0.0, 0.0, 0.0]
    values = [float(v) for v in box[:4]]
    while len(values) < 4:
        values.append(0.0)
    return values[0], values[1], values[2], values[3]


def tick_world_height(rec: dict) -> float:
    """M1 世界身高：优先用标点躯干身高（body_height_px），旧版基线回退 alpha 包围盒高度。"""
    height = rec.get("body_height_px")
    if not isinstance(height, (int, float)) or isinstance(height, bool):
        height = rec.get("visible_height") or 0.0
    return float(height) * float(rec.get("render_scale") or 0.0)


def tick_neutral_world(rec: dict) -> float:
    height = rec.get("neutral_ref_height_px")
    if not isinstance(height, (int, float)) or isinstance(height, bool):
        height = rec.get("body_height_px")
    if not isinstance(height, (int, float)) or isinstance(height, bool):
        height = rec.get("visible_height") or 0.0
    return float(height) * float(rec.get("render_scale") or 0.0)


def has_truth_fields(doc: dict) -> bool:
    """新版真值报告：首条 tick 记录带 root_screen_x（不看 meta.tag，旧 T1 基线没有该字段）。"""
    scenarios = doc.get("scenarios")
    if not isinstance(scenarios, dict):
        return False
    for name in ordered_scenarios(doc):
        rows = scenario_rows(doc, name)
        if rows:
            return "root_screen_x" in rows[0]
    return False


def has_scale_contract(doc: dict) -> bool:
    return any(
        "standing_height_world" in row
        for name in ordered_scenarios(doc) for row in scenario_rows(doc, name)
    )


def tick_root_x(rec: dict) -> float:
    x, _y, w, _h = tick_bbox(rec)
    return x + w / 2.0


def tick_bottom_y(rec: dict) -> float:
    _x, y, _w, h = tick_bbox(rec)
    return y + h


def is_run(rec: dict) -> bool:
    return str(rec.get("action", "")) in RUN_ACTIONS


def scenario_rows(doc: dict, name: str) -> list[dict]:
    rows = doc.get("scenarios", {}).get(name)
    if not isinstance(rows, list):
        return []
    return [r for r in rows if isinstance(r, dict)]


def consecutive_pairs(rows: list[dict]):
    """相邻两条记录，且 tick 差为 1（跨场景拼接处不会被当成相邻）。"""
    for prev, cur in zip(rows, rows[1:]):
        if int(cur.get("tick", -999)) - int(prev.get("tick", -999)) == 1:
            yield prev, cur


def ordered_scenarios(doc: dict) -> list[str]:
    names = [n for n in CONTRACT_SCENARIOS if n in doc.get("scenarios", {})]
    extra = [n for n in doc.get("scenarios", {}) if n not in CONTRACT_SCENARIOS]
    return names + sorted(extra)


def scenario_fighter(name: str) -> str:
    tail = name.rsplit("_", 1)[-1]
    return tail if tail in FIGHTER_IDS else name


def scenario_sep(name: str) -> str:
    return name.split("_", 1)[-1] if name.startswith("S4_") else name


_SCALE_CONFIG: dict | None = None


def run_stride_world(doc: dict, fighter: str) -> float:
    """读取 data/config/fighter-scale.json 的 run_stride_world；缺失时回退 summary 里采集时写入的值。"""
    global _SCALE_CONFIG
    if _SCALE_CONFIG is None:
        config = Path(__file__).resolve().parent.parent / "data" / "config" / "fighter-scale.json"
        try:
            _SCALE_CONFIG = json.loads(config.read_text(encoding="utf-8")).get("profiles", {})
        except (OSError, json.JSONDecodeError):
            _SCALE_CONFIG = {}
    value = (_SCALE_CONFIG.get(fighter) or {}).get("run_stride_world")
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return float(value)
    summary = doc.get("summary")
    declared = summary.get("M5", {}).get(f"{fighter}_stride_world") if isinstance(summary, dict) else None
    if isinstance(declared, (int, float)) and not isinstance(declared, bool):
        return float(declared)
    return 0.0


# --------------------------------------------------------------------------- #
# 指标计算
# --------------------------------------------------------------------------- #


@dataclass
class ScenarioStats:
    name: str
    count: int = 0
    actions: dict[str, int] = field(default_factory=dict)
    keys: dict[str, int] = field(default_factory=dict)
    heights: list[float] = field(default_factory=list)
    bottoms: list[float] = field(default_factory=list)
    zooms: list[float] = field(default_factory=list)
    tick_first: int = 0
    tick_last: int = 0


@dataclass
class Report:
    doc: dict
    path: Path
    stats: dict[str, ScenarioStats]
    checks: list[Check]
    m1_rows: list[dict]
    m2: dict
    m3: dict
    m4: dict
    m5: dict
    m6: dict
    m7: dict
    consistency: dict

    @property
    def scenario_count(self) -> int:
        return len(self.stats)

    @property
    def tick_count(self) -> int:
        return sum(s.count for s in self.stats.values())


def collect_stats(doc: dict) -> dict[str, ScenarioStats]:
    out: dict[str, ScenarioStats] = {}
    for name in ordered_scenarios(doc):
        rows = scenario_rows(doc, name)
        stat = ScenarioStats(name=name, count=len(rows))
        for rec in rows:
            action = str(rec.get("action", ""))
            stat.actions[action] = stat.actions.get(action, 0) + 1
            key = str(rec.get("key", ""))
            stat.keys[key] = stat.keys.get(key, 0) + 1
            stat.heights.append(tick_world_height(rec))
            stat.bottoms.append(tick_bottom_y(rec))
            stat.zooms.append(float(rec.get("zoom_factor") or 0.0))
        if rows:
            stat.tick_first = int(rows[0].get("tick", 0))
            stat.tick_last = int(rows[-1].get("tick", 0))
        out[name] = stat
    return out


def compute_m1(doc: dict) -> list[dict]:
    """M1 世界身高：按 (场景, 动作) 分组，输出 min / 中位 / max。"""
    rows: list[dict] = []
    for name in ordered_scenarios(doc):
        grouped: dict[str, list[float]] = {}
        for rec in scenario_rows(doc, name):
            grouped.setdefault(str(rec.get("action", "")), []).append(tick_world_height(rec))
        for action, values in sorted(grouped.items(), key=lambda kv: (-len(kv[1]), kv[0])):
            clean = [v for v in values if v > 0]
            if not clean:
                rows.append({"scenario": name, "action": action, "count": len(values), "min": 0.0, "median": 0.0, "max": 0.0, "spread": 0.0})
                continue
            rows.append(
                {
                    "scenario": name,
                    "action": action or "(空)",
                    "count": len(values),
                    "min": min(clean),
                    "median": statistics.median(clean),
                    "max": max(clean),
                    "spread": max(clean) - min(clean),
                }
            )
    return rows


def compute_m2(doc: dict) -> dict:
    """M2 帧间跳变：新版真值报告跨动作用中立基准身高、同动作用相邻帧 render_scale；旧版回退 M1 相邻差。"""
    truth = has_truth_fields(doc)
    by_atlas = has_scale_contract(doc)
    dimension = "key" if by_atlas else "action"
    best_pct = 0.0
    best_cross = 0.0
    best_same = 0.0
    best_at: dict | None = None
    transitions: dict[str, dict] = {}
    per_scenario: dict[str, float] = {}
    for name in ordered_scenarios(doc):
        rows = scenario_rows(doc, name)
        local_best = 0.0
        for prev, cur in consecutive_pairs(rows):
            cross = prev.get(dimension) != cur.get(dimension)
            if truth and cross:
                before, after = tick_neutral_world(prev), tick_neutral_world(cur)
            elif truth:
                before, after = float(prev.get("render_scale") or 0.0), float(cur.get("render_scale") or 0.0)
            else:
                before, after = tick_world_height(prev), tick_world_height(cur)
            if before <= 0.0:
                continue
            pct = abs(after - before) / before * 100.0
            label = f"{prev.get('action', '')}→{cur.get('action', '')}"
            entry = transitions.setdefault(
                label, {"count": 0, "max_pct": 0.0, "scenario": name, "tick": 0, "kind": "cross_action" if cross else "same_action"}
            )
            entry["count"] += 1
            if pct > entry["max_pct"]:
                entry.update({"max_pct": pct, "scenario": name, "tick": int(cur.get("tick", 0))})
            if pct > best_pct:
                best_pct = pct
                best_at = {
                    "scenario": name,
                    "tick": int(cur.get("tick", 0)),
                    "from": str(prev.get("action", "")),
                    "to": str(cur.get("action", "")),
                    "before": before,
                    "after": after,
                }
            if cross:
                best_cross = max(best_cross, pct)
            else:
                best_same = max(best_same, pct)
            local_best = max(local_best, pct)
        if rows:
            per_scenario[name] = local_best
    return {
        "max_pct": best_pct,
        "cross_action_max_pct": best_cross,
        "same_action_render_scale_max_pct": best_same,
        "at": best_at,
        "transitions": transitions,
        "per_scenario": per_scenario,
    }


def compute_m3(doc: dict) -> dict:
    """M3 根点抖动：residual = Δroot_screen_x − (Δf.x − Δround(camera)) * zoom，跑步阶段。"""
    out: dict[str, dict] = {}
    for name in ordered_scenarios(doc):
        if not name.startswith("S1_"):
            continue
        fighter = scenario_fighter(name)
        rows = scenario_rows(doc, name)
        residuals: list[float] = []
        worst = (0.0, 0)
        for prev, cur in consecutive_pairs(rows):
            if not (is_run(prev) and is_run(cur)):
                continue
            if "root_screen_x" in cur and "root_screen_x" in prev:
                d_root = float(cur["root_screen_x"]) - float(prev["root_screen_x"])
                d_cam = float(cur.get("camera_round") or 0.0) - float(prev.get("camera_round") or 0.0)
            else:
                d_root = tick_root_x(cur) - tick_root_x(prev)
                d_cam = 0.0
            d_world = float(cur.get("x", 0.0)) - float(prev.get("x", 0.0))
            zoom = float(cur.get("zoom_factor") or 0.0)
            residual = d_root - (d_world - d_cam) * zoom
            residuals.append(residual)
            if abs(residual) > abs(worst[0]):
                worst = (residual, int(cur.get("tick", 0)))
        if not residuals:
            out[fighter] = {"rms_px": 0.0, "max_px": 0.0, "mean_px": 0.0, "n": 0, "scenario": name, "worst_tick": 0, "worst_px": 0.0}
            continue
        rms = math.sqrt(sum(r * r for r in residuals) / len(residuals))
        out[fighter] = {
            "rms_px": rms,
            "max_px": max(abs(r) for r in residuals),
            "mean_px": statistics.fmean(residuals),
            "n": len(residuals),
            "scenario": name,
            "worst_tick": worst[1],
            "worst_px": worst[0],
        }
    return out


def compute_m4(doc: dict) -> dict:
    """M4 垂直起伏：接地支撑帧脚底屏幕 y 的峰峰值，换算成世界 px；另记全周期含腾空的抬脚量。"""
    out: dict[str, dict] = {}
    for name in ordered_scenarios(doc):
        if not name.startswith("S1_"):
            continue
        fighter = scenario_fighter(name)
        run_rows = [rec for rec in scenario_rows(doc, name) if is_run(rec)]
        bottoms = [tick_bottom_y(rec) for rec in run_rows]
        support = [tick_bottom_y(rec) for rec in run_rows if str(rec.get("contact")) in ("L", "R")]
        if len(bottoms) < 2:
            out[fighter] = {"pp_screen_px": 0.0, "pp_world_px": 0.0, "zoom_median": 0.0, "n": len(bottoms),
                            "bottom_min": 0.0, "bottom_max": 0.0, "flight_clearance_world_pp": 0.0}
            continue
        zooms = [float(rec.get("zoom_factor") or 0.0) for rec in run_rows]
        zoom = statistics.median(zooms) if zooms else 0.0
        measured = support if support else bottoms
        pp_screen = max(measured) - min(measured)
        flight_screen = max(bottoms) - min(bottoms)
        out[fighter] = {
            "pp_screen_px": pp_screen,
            "pp_world_px": pp_screen / zoom if zoom > 0 else 0.0,
            "zoom_median": zoom,
            "n": len(measured),
            "bottom_min": min(measured),
            "bottom_max": max(measured),
            "flight_clearance_world_pp": flight_screen / zoom if zoom > 0 else 0.0,
        }
    return out


def compute_m5(doc: dict) -> dict:
    """M5 步幅比：新版真值报告用跑步图集逐格推进量 ÷ (实测周期数 × run_stride_world)；旧版回退 foot_anchor 极差近似。"""
    note = "stride ratio from run-atlas cell advance vs run_stride_world"
    if not has_truth_fields(doc):
        return compute_m5_legacy(doc)
    out: dict[str, dict] = {}
    for name in ordered_scenarios(doc):
        if not name.startswith("S1_"):
            continue
        fighter = scenario_fighter(name)
        run_rows = [rec for rec in scenario_rows(doc, name) if is_run(rec)]
        if len(run_rows) < 2:
            out[fighter] = {"ratio": 0.0, "foot_range_px": 0.0, "scale_median": 0.0, "disp_per_cycle": 0.0,
                            "cycles": 0.0, "disp_total": 0.0, "stride_world": 0.0, "note": note}
            continue
        scales = [float(rec.get("render_scale") or 0.0) for rec in run_rows]

        disp_total = 0.0
        cells_advanced = 0
        for prev, cur in consecutive_pairs(run_rows):
            if not (str(cur.get("key", "")).endswith("-run") and str(prev.get("key", "")).endswith("-run")):
                continue
            disp_total += abs(float(cur.get("x", 0.0)) - float(prev.get("x", 0.0)))
            advance = int(cur.get("cell", 0)) - int(prev.get("cell", 0))
            cells_advanced += advance + 16 if advance < 0 else advance

        cycles = cells_advanced / 16.0
        stride_world = run_stride_world(doc, fighter)
        disp_per_cycle = disp_total / cycles if cycles > 0 else 0.0
        ratio = disp_per_cycle / stride_world if stride_world > 0 else 0.0
        out[fighter] = {
            "ratio": ratio,
            "foot_range_px": 0.0,
            "scale_median": statistics.median(scales) if scales else 0.0,
            "disp_per_cycle": disp_per_cycle,
            "cycles": cycles,
            "disp_total": disp_total,
            "cycle_ticks": float(cells_advanced),
            "stride_world": stride_world,
            "note": note,
        }
    return out


def compute_m5_legacy(doc: dict) -> dict:
    """M5 步幅比（近似）：每循环世界位移 ÷ (foot_anchor x 极差 × scale)。"""
    note = "approx using foot_anchor range before T3 contact"
    out: dict[str, dict] = {}
    for name in ordered_scenarios(doc):
        if not name.startswith("S1_"):
            continue
        fighter = scenario_fighter(name)
        run_rows = [rec for rec in scenario_rows(doc, name) if is_run(rec)]
        if len(run_rows) < 2:
            out[fighter] = {"ratio": 0.0, "foot_range_px": 0.0, "scale_median": 0.0, "disp_per_cycle": 0.0, "cycles": 0.0, "disp_total": 0.0, "note": note}
            continue
        foot_xs = [float(rec["foot"][0]) for rec in run_rows if isinstance(rec.get("foot"), (list, tuple)) and rec["foot"]]
        scales = [float(rec.get("render_scale") or 0.0) for rec in run_rows]
        cells = [int(rec.get("cell", 0)) for rec in run_rows]

        disp_total = 0.0
        for prev, cur in consecutive_pairs(run_rows):
            disp_total += abs(float(cur.get("x", 0.0)) - float(prev.get("x", 0.0)))

        cycle_cells = max(cells) + 1 if cells and max(cells) >= 7 else 16
        runs: list[int] = []
        last_cell, run_length = None, 0
        for rec in run_rows:
            cell = int(rec.get("cell", 0))
            if cell == last_cell:
                run_length += 1
            else:
                if last_cell is not None:
                    runs.append(run_length)
                last_cell, run_length = cell, 1
        if last_cell is not None:
            runs.append(run_length)
        per_cell_med = statistics.median(runs) if runs else 1
        cycle_ticks = cycle_cells * per_cell_med
        cycles = len(run_rows) / cycle_ticks if cycle_ticks > 0 else 0.0

        foot_range = (max(foot_xs) - min(foot_xs)) if foot_xs else 0.0
        scale = statistics.median(scales) if scales else 0.0
        stride_world = foot_range * scale
        disp_per_cycle = disp_total / cycles if cycles > 0 else 0.0
        ratio = disp_per_cycle / stride_world if stride_world > 0 else 0.0
        out[fighter] = {
            "ratio": ratio,
            "foot_range_px": foot_range,
            "scale_median": scale,
            "disp_per_cycle": disp_per_cycle,
            "cycles": cycles,
            "disp_total": disp_total,
            "cycle_ticks": float(cycle_ticks),
            "note": note,
        }
    return out


def compute_m6(doc: dict) -> dict:
    """M6 屏幕占比：屏幕包围盒高度 ÷ 视口高度（S4 每个间距）。"""
    out: dict[str, dict] = {}
    for name in ordered_scenarios(doc):
        if not name.startswith("S4_"):
            continue
        ratios = [tick_bbox(rec)[3] / VIEW_H for rec in scenario_rows(doc, name)]
        ratios = [r for r in ratios if r > 0]
        key = scenario_sep(name)
        if not ratios:
            out[key] = {"median": 0.0, "min": 0.0, "max": 0.0, "n": 0, "scenario": name}
            continue
        out[key] = {
            "median": statistics.median(ratios),
            "min": min(ratios),
            "max": max(ratios),
            "n": len(ratios),
            "scenario": name,
        }
    return out


def compute_m7(doc: dict) -> dict:
    """M7 镜头稳定性：S4 静止时每 tick 的 |Δcamera| 与 |Δzoom| 最大值。"""
    out: dict[str, dict] = {}
    for name in ordered_scenarios(doc):
        if not name.startswith("S4_"):
            continue
        key = scenario_sep(name)
        d_cam = 0.0
        d_zoom = 0.0
        settled_cam = 0.0
        settled_zoom = 0.0
        for prev, cur in consecutive_pairs(scenario_rows(doc, name)):
            step_cam = abs(float(cur.get("camera", 0.0)) - float(prev.get("camera", 0.0)))
            step_zoom = abs(float(cur.get("zoom_factor", 0.0)) - float(prev.get("zoom_factor", 0.0)))
            d_cam = max(d_cam, step_cam)
            d_zoom = max(d_zoom, step_zoom)
            # 场景起手若干 tick 在收敛，去掉它们后的稳态抖动更能说明「动画是否带镜头」
            if int(prev.get("tick", 0)) >= SETTLE_TICKS:
                settled_cam = max(settled_cam, step_cam)
                settled_zoom = max(settled_zoom, step_zoom)
        out[key] = {
            "d_camera": d_cam,
            "d_zoom": d_zoom,
            "settled_d_camera": settled_cam,
            "settled_d_zoom": settled_zoom,
            "scenario": name,
        }
    entries = list(out.values())
    out["max_delta_camera"] = max((entry["d_camera"] for entry in entries), default=0.0)
    out["max_delta_zoom"] = max((entry["d_zoom"] for entry in entries), default=0.0)
    return out


def compute_consistency(doc: dict) -> dict:
    """数据自洽：包围盒高度应与 visible_height * render_scale * zoom 一致（口径固定，不随真值字段变化）。"""
    worst = 0.0
    worst_at = ""
    n = 0
    for name in ordered_scenarios(doc):
        for rec in scenario_rows(doc, name):
            expect = float(rec.get("visible_height") or 0.0) * float(rec.get("render_scale") or 0.0) * float(rec.get("zoom_factor") or 0.0)
            got = tick_bbox(rec)[3]
            if expect <= 0.0 or got <= 0.0:
                continue
            n += 1
            delta = abs(got - expect)
            if delta > worst:
                worst = delta
                worst_at = f"{name} tick {rec.get('tick')}"
    return {"max_delta_px": worst, "at": worst_at, "n": n}


def build_report(doc: dict, path: Path) -> Report:
    return Report(
        doc=doc,
        path=path,
        stats=collect_stats(doc),
        checks=check_contract(doc),
        m1_rows=compute_m1(doc),
        m2=compute_m2(doc),
        m3=compute_m3(doc),
        m4=compute_m4(doc),
        m5=compute_m5(doc),
        m6=compute_m6(doc),
        m7=compute_m7(doc),
        consistency=compute_consistency(doc),
    )


# --------------------------------------------------------------------------- #
# 官方合理性检查（阈值来自任务书，不在本脚本里调整）
# --------------------------------------------------------------------------- #


def official_checks(rep: Report) -> list[Check]:
    checks: list[Check] = []

    if has_truth_fields(rep.doc):
        if has_scale_contract(rep.doc):
            samples = [row for name in ordered_scenarios(rep.doc) for row in scenario_rows(rep.doc, name)]
            deviations = [
                abs(tick_neutral_world(row) / float(row["standing_height_world"]) - 1.0) * 100.0
                for row in samples if float(row.get("standing_height_world", 0.0)) > 0.0
            ]
            max_height_drift = max(deviations, default=float("inf"))
            cross = rep.m2["cross_action_max_pct"]
            same = rep.m2["same_action_render_scale_max_pct"]
            vertical = max((row["pp_world_px"] for row in rep.m4.values()), default=float("inf"))
            ratios = [row["ratio"] for row in rep.m5.values()]
            checks.extend([
                Check("M1 中立身高偏差 <= 3%", len(deviations) == len(samples) and max_height_drift <= 3.0,
                      f"最大偏差 {max_height_drift:.3f}%"),
                Check("M2 跨图集中立跳变 <= 2%，图集内缩放跳变 = 0%",
                      cross <= 2.0 and same <= 1e-9, f"跨图集 {cross:.3f}%，图集内 {same:.3f}%"),
                Check("M4 接地起伏 <= 4 px", vertical <= 4.0, f"最大 {vertical:.3f} px"),
                Check("M5 步幅比 0.90~1.10", bool(ratios) and all(0.90 <= ratio <= 1.10 for ratio in ratios),
                      " / ".join(f"{ratio:.4f}" for ratio in ratios)),
            ])
        m3_values = {k: v for k, v in rep.m3.items() if v["n"] > 0}
        if m3_values:
            fighter, entry = max(m3_values.items(), key=lambda kv: kv[1]["rms_px"])
            checks.append(
                Check(
                    "M3 各形态根点抖动 RMS <= 1.0 px",
                    entry["rms_px"] <= 1.0,
                    f"{fighter} rms_px = {entry['rms_px']:.3f} px（max {entry['max_px']:.2f} px）",
                )
            )
        else:
            checks.append(Check("M3 各形态根点抖动 RMS <= 1.0 px", False, "跑步阶段没有可用的相邻 tick"))

        sep300 = rep.m6.get("sep300")
        if sep300 and sep300["n"] > 0:
            ok = 0.14 <= sep300["median"] <= 0.17
            checks.append(
                Check(
                    "S4 sep300 的 M6 在 0.14~0.17",
                    ok,
                    f"median = {sep300['median']:.4f}（{sep300['median'] * VIEW_H:.1f} / {VIEW_H:.0f} px）",
                )
            )
        else:
            checks.append(Check("S4 sep300 的 M6 在 0.14~0.17", False, "缺少 S4_sep300 数据"))
        return checks

    m3_values = {k: v for k, v in rep.m3.items() if v["n"] > 0}
    if m3_values:
        fighter, entry = max(m3_values.items(), key=lambda kv: kv[1]["max_px"])
        checks.append(
            Check(
                "M3 根点抖动最大值 > 10 px（基线应能测出滑步）",
                entry["max_px"] > 10.0,
                f"{fighter} max_px = {entry['max_px']:.2f} px（rms {entry['rms_px']:.2f} px）",
            )
        )
    else:
        checks.append(Check("M3 根点抖动最大值 > 10 px（基线应能测出滑步）", False, "跑步阶段没有可用的相邻 tick"))

    sep300 = rep.m6.get("sep300")
    if sep300 and sep300["n"] > 0:
        ok = 0.17 <= sep300["median"] <= 0.19
        checks.append(
            Check(
                "S4 sep300 的 M6 在 0.17~0.19",
                ok,
                f"median = {sep300['median']:.4f}（{sep300['median'] * VIEW_H:.1f} / {VIEW_H:.0f} px）",
            )
        )
    else:
        checks.append(Check("S4 sep300 的 M6 在 0.17~0.19", False, "缺少 S4_sep300 数据"))
    return checks


def check_contract_summary(rep: Report) -> list[dict]:
    """把 summary 里的值和重算值并排，只做核对，不改判定。"""
    rows: list[dict] = []
    summary = rep.doc.get("summary") if isinstance(rep.doc.get("summary"), dict) else {}

    def add(label: str, declared, computed, unit: str) -> None:
        if declared is None:
            rows.append({"label": label, "declared": None, "computed": computed, "unit": unit})
            return
        try:
            declared_v = float(declared)
        except (TypeError, ValueError):
            rows.append({"label": label, "declared": None, "computed": computed, "unit": unit})
            return
        delta = computed - declared_v
        rows.append({"label": label, "declared": declared_v, "computed": computed, "unit": unit, "delta": delta})

    m1 = summary.get("M1", {}).get("by_action", {}) if isinstance(summary.get("M1"), dict) else {}
    for action, entry in m1.items():
        if not isinstance(entry, dict):
            continue
        values = [row for row in rep.m1_rows if row["action"] == action]
        if not values:
            continue
        add(f"M1.by_action[{action}].min", entry.get("min"), min(r["min"] for r in values), "px")
        add(f"M1.by_action[{action}].max", entry.get("max"), max(r["max"] for r in values), "px")

    m2 = summary.get("M2", {}) if isinstance(summary.get("M2"), dict) else {}
    add("M2.max_jump_pct", m2.get("max_jump_pct"), rep.m2["max_pct"], "%")

    m3 = summary.get("M3", {}) if isinstance(summary.get("M3"), dict) else {}
    for fighter, entry in rep.m3.items():
        declared = m3.get(fighter, {}) if isinstance(m3.get(fighter), dict) else {}
        add(f"M3.{fighter}.rms_px", declared.get("rms_px"), entry["rms_px"], "px")
        add(f"M3.{fighter}.max_px", declared.get("max_px"), entry["max_px"], "px")

    m4 = summary.get("M4", {}) if isinstance(summary.get("M4"), dict) else {}
    for fighter, entry in rep.m4.items():
        add(f"M4.{fighter}_world_pp", m4.get(f"{fighter}_world_pp"), entry["pp_world_px"], "world px")
        add(f"M4.{fighter}_flight_clearance_world_pp", m4.get(f"{fighter}_flight_clearance_world_pp"),
            entry.get("flight_clearance_world_pp", 0.0), "world px")

    m5 = summary.get("M5", {}) if isinstance(summary.get("M5"), dict) else {}
    for fighter, entry in rep.m5.items():
        add(f"M5.{fighter}_stride_ratio_approx", m5.get(f"{fighter}_stride_ratio_approx"), entry["ratio"], "")

    m6 = summary.get("M6", {}) if isinstance(summary.get("M6"), dict) else {}
    for key, entry in rep.m6.items():
        add(f"M6.{key}", m6.get(key), entry["median"], "ratio")

    m7 = summary.get("M7", {}) if isinstance(summary.get("M7"), dict) else {}
    add("M7.max_delta_camera", m7.get("max_delta_camera"), rep.m7["max_delta_camera"], "world px")
    add("M7.max_delta_zoom", m7.get("max_delta_zoom"), rep.m7["max_delta_zoom"], "")
    return rows


def summary_mismatches(rep: Report) -> list[dict]:
    out = []
    for row in check_contract_summary(rep):
        if row.get("declared") is None:
            continue
        delta = row.get("delta", 0.0)
        tol = max(0.02, abs(row["computed"]) * 0.01)
        if abs(delta) > tol:
            out.append(row)
    return out


# --------------------------------------------------------------------------- #
# Markdown 渲染工具
# --------------------------------------------------------------------------- #


def text_width(text: str) -> int:
    return sum(2 if unicodedata.east_asian_width(ch) in "WF" else 1 for ch in text)


def pad(text: str, width: int, align: str = "left") -> str:
    filler = " " * max(0, width - text_width(text))
    if align == "right":
        return filler + text
    if align == "center":
        left = len(filler) // 2
        return " " * left + text + " " * (len(filler) - left)
    return text + filler


def md_table(headers: list[str], rows: list[list[str]], aligns: list[str] | None = None) -> str:
    if aligns is None:
        aligns = ["left"] * len(headers)
    widths = [text_width(h) for h in headers]
    for row in rows:
        for i, cell in enumerate(row[: len(headers)]):
            widths[i] = max(widths[i], text_width(cell))
    head = "| " + " | ".join(pad(h, widths[i]) for i, h in enumerate(headers)) + " |"
    rule_cells = []
    for i in range(len(headers)):
        mark = {"right": "---:", "center": ":---:", "left": "---"}[aligns[i]]
        rule_cells.append("-" * max(3, widths[i]) if aligns[i] == "left" else mark)
    rule = "| " + " | ".join(rule_cells) + " |"
    body = []
    for row in rows:
        cells = [pad(str(row[i]) if i < len(row) else "", widths[i], aligns[i]) for i in range(len(headers))]
        body.append("| " + " | ".join(cells) + " |")
    return "\n".join([head, rule] + body)


def f(value: float | None, digits: int = 2) -> str:
    if value is None:
        return "—"
    return f"{value:.{digits}f}"


def f_signed(value: float | None, digits: int = 2) -> str:
    if value is None:
        return "—"
    return f"{value:+.{digits}f}"


def f_pct(value: float | None, digits: int = 2) -> str:
    if value is None:
        return "—"
    return f"{value:+.{digits}f}%"


def spark(values: list[float], width: int = 56) -> str:
    clean = [v for v in values if v is not None and math.isfinite(v)]
    if not clean:
        return ""
    if len(clean) > width:
        step = len(clean) / width
        binned = []
        for i in range(width):
            lo = int(i * step)
            hi = max(lo + 1, int((i + 1) * step))
            chunk = clean[lo:hi]
            binned.append(sum(chunk) / len(chunk))
        series = binned
    else:
        series = clean
    lo, hi = min(series), max(series)
    if hi - lo < 1e-9:
        return BLOCKS[3] * len(series)
    out = []
    for v in series:
        idx = int(round((v - lo) / (hi - lo) * (len(BLOCKS) - 1)))
        out.append(BLOCKS[idx])
    return "".join(out)


def bar(value: float, vmax: float, width: int = 30) -> str:
    if vmax <= 0:
        return ""
    filled = int(round(value / vmax * width))
    filled = max(0, min(width, filled))
    return "█" * filled + "·" * (width - filled)


def meta_table(doc: dict, path: Path) -> str:
    meta = doc.get("meta") if isinstance(doc.get("meta"), dict) else {}
    rows = [
        ["数据文件", f"`{path.as_posix()}`"],
        ["commit", str(meta.get("commit", "—"))],
        ["tag", str(meta.get("tag", "—"))],
        ["数据生成时间", str(meta.get("generated_at", "—"))],
        ["报告生成时间", datetime.now().isoformat(timespec="seconds")],
    ]
    return md_table(["项目", "值"], rows)


# --------------------------------------------------------------------------- #
# 对比用的扁平指标清单
# --------------------------------------------------------------------------- #


@dataclass
class MetricRow:
    key: str
    label: str
    value: float | None
    unit: str
    better: str  # lower / higher / neutral / target1 / band
    target: str = "—"
    band: tuple[float, float] | None = None


def metric_rows(rep: Report, min_transition_pct: float = 1.0) -> list[MetricRow]:
    """把 Report 摊平成一行一个指标；min_transition_pct 控制 M2 过渡行是否列 0 值抖动。"""
    rows: list[MetricRow] = []

    grouped: dict[str, list[dict]] = {}
    for row in rep.m1_rows:
        if row["scenario"].startswith("S4_"):
            continue  # S4 是固定间距的取景场景，人物可能被整体缩小，不参与身高横比
        grouped.setdefault(row["action"], []).append(row)
    for action in sorted(grouped, key=lambda a: -sum(r["count"] for r in grouped[a])):
        total = sum(r["count"] for r in grouped[action])
        if total < MIN_GROUP:
            continue
        values = [r["median"] for r in grouped[action]]
        rows.append(
            MetricRow(
                key=f"M1.{action}.median",
                label=f"M1 世界身高中位数 · {action}",
                value=statistics.median(values),
                unit="px",
                better="neutral",
            )
        )

    # 站立与跑步的身高差：§1.2 里两条缩放路径不同，这里把差值单列一行
    idle = [r for r in rep.m1_rows if r["action"] == "站立"]
    run = [r for r in rep.m1_rows if r["action"] in RUN_ACTIONS]
    if idle and run:
        idle_med = statistics.median([r["median"] for r in idle])
        run_med = statistics.median([r["median"] for r in run])
        if idle_med > 0:
            rows.append(
                MetricRow(
                    key="D1.idle_run_gap_pct",
                    label="派生：站立与跑步的身高差",
                    value=(run_med - idle_med) / idle_med * 100.0,
                    unit="%",
                    better="target0",
                    target="0%",
                )
            )

    rows.append(MetricRow("M2.max_jump_pct", "M2 帧间身高跳变最大值", rep.m2["max_pct"], "%", "lower"))
    for label, entry in rep.m2["transitions"].items():
        if entry["count"] >= 2 and entry["max_pct"] >= min_transition_pct:
            rows.append(MetricRow(f"M2.transition.{label}", f"M2 跳变 · {label}", entry["max_pct"], "%", "lower"))

    truth = has_truth_fields(rep.doc)
    for fighter in sorted(rep.m3):
        entry = rep.m3[fighter]
        if entry["n"] == 0:
            continue
        rows.append(MetricRow(f"M3.{fighter}.rms_px", f"M3 根点抖动 RMS · {fighter}", entry["rms_px"], "屏幕 px", "lower"))
        rows.append(
            MetricRow(
                f"M3.{fighter}.max_px",
                f"M3 根点抖动最大 · {fighter}",
                entry["max_px"],
                "屏幕 px",
                "lower",
                "—（真值报告）" if truth else "> 10（基线合理性）",
            )
        )

    for fighter in sorted(rep.m4):
        entry = rep.m4[fighter]
        if entry["n"] == 0:
            continue
        rows.append(MetricRow(f"M4.{fighter}_world_pp", f"M4 接地垂直起伏峰峰值 · {fighter}", entry["pp_world_px"], "世界 px", "lower"))
        if entry.get("flight_clearance_world_pp"):
            rows.append(
                MetricRow(
                    f"M4.{fighter}_flight_clearance_world_pp",
                    f"M4 全周期含腾空抬脚量 · {fighter}",
                    entry["flight_clearance_world_pp"],
                    "世界 px",
                    "neutral",
                )
            )

    for fighter in sorted(rep.m5):
        entry = rep.m5[fighter]
        if entry["cycles"] <= 0:
            continue
        rows.append(MetricRow(f"M5.{fighter}_stride_ratio_approx", f"M5 步幅比 · {fighter}", entry["ratio"], "ratio", "target1", "1.0"))

    for key in ("sep120", "sep300", "sep600", "sep900"):
        entry = rep.m6.get(key)
        if not entry or entry["n"] == 0:
            continue
        band = None
        band_text = "—"
        if key == "sep300":
            if has_truth_fields(rep.doc):
                band, band_text = (0.14, 0.17), "0.14~0.17"
            else:
                band, band_text = (0.17, 0.19), "0.17~0.19"
        rows.append(
            MetricRow(
                f"M6.{key}",
                f"M6 屏幕占比 · {key}",
                entry["median"],
                "ratio",
                "band" if band else "neutral",
                band_text,
                band,
            )
        )

    rows.append(MetricRow("M7.max_delta_camera", "M7 镜头位移最大值", rep.m7["max_delta_camera"], "世界 px", "lower"))
    rows.append(MetricRow("M7.max_delta_zoom", "M7 缩放变化最大值", rep.m7["max_delta_zoom"], "ratio", "lower"))
    return rows


def direction_text(better: str) -> str:
    return {
        "lower": "越小越好",
        "higher": "越大越好",
        "target1": "趋近 1.0",
        "target0": "趋近 0",
        "band": "落在目标带",
        "neutral": "仅记录",
    }.get(better, "仅记录")


def judge(better: str, base: float | None, now: float | None, band: tuple[float, float] | None) -> str:
    if base is None or now is None:
        return "新增/缺失"
    tol = max(1e-4, abs(base) * 0.005)
    if better == "lower":
        if now < base - tol:
            return "改善 ✓"
        if now > base + tol:
            return "恶化 ✗"
        return "持平 ="
    if better == "higher":
        if now > base + tol:
            return "改善 ✓"
        if now < base - tol:
            return "恶化 ✗"
        return "持平 ="
    if better == "target1":
        d0, d1 = abs(base - 1.0), abs(now - 1.0)
        if d1 < d0 - tol:
            return "改善 ✓"
        if d1 > d0 + tol:
            return "恶化 ✗"
        return "持平 ="
    if better == "target0":
        d0, d1 = abs(base), abs(now)
        if d1 < d0 - tol:
            return "改善 ✓"
        if d1 > d0 + tol:
            return "恶化 ✗"
        return "持平 ="
    if better == "band" and band:
        inside_base = band[0] <= base <= band[1]
        inside_now = band[0] <= now <= band[1]
        if inside_now and not inside_base:
            return "入带 ✓"
        if inside_base and not inside_now:
            return "出带 ✗"
        return "带内 =" if inside_now else "带外 —"
    return "—"


# --------------------------------------------------------------------------- #
# 单文件报告
# --------------------------------------------------------------------------- #


def render_single(rep: Report) -> str:
    doc = rep.doc
    official = official_checks(rep)
    contract_pass = sum(1 for c in rep.checks if c.ok)

    actions: dict[str, int] = {}
    keys: set[str] = set()
    for stat in rep.stats.values():
        for action, count in stat.actions.items():
            actions[action] = actions.get(action, 0) + count
        keys.update(stat.keys)

    lines: list[str] = []
    lines.append(f"# 指标体检表 · {rep.path.name}")
    lines.append("")
    lines.append(meta_table(doc, rep.path))
    lines.append("")
    tag_text = str((doc.get("meta") or {}).get("tag") or "")
    if "synthetic" in tag_text.lower() or "fixture" in tag_text.lower():
        lines.append("> ⚠ 这份 JSON 的 meta.tag 是 `" + tag_text + "`：它是**合成契约样本**，不是游戏实测数据。此报告只用于验证脚本对契约的解析与显示，指标数值本身没有美术意义。")
        lines.append("")

    lines.append("## 1. 结论速览")
    lines.append("")
    lines.append(
        md_table(
            ["项目", "值"],
            [
                ["场景数 / tick 总数", f"{rep.scenario_count} / {rep.tick_count}"],
                ["动作种类", f"{len(actions)}（{', '.join(list(actions)[:8])}{'…' if len(actions) > 8 else ''}）"],
                ["图集 key 数", str(len(keys))],
                ["官方合理性检查", f"{sum(1 for c in official if c.ok)}/{len(official)} 通过"],
                ["契约检查", f"{contract_pass}/{len(rep.checks)} 通过"],
                [
                    "summary 交叉核对",
                    "一致" if not summary_mismatches(rep) else f"{len(summary_mismatches(rep))} 处偏差（见 §12）",
                ],
            ],
        )
    )
    lines.append("")
    lines.append("官方合理性检查：")
    lines.append("")
    lines.append(md_table(["检查项", "结果", "实测"], [[c.name, "✓" if c.ok else "✗", c.detail] for c in official]))
    lines.append("")

    # ---- 观察点，只陈述事实
    observations: list[str] = []
    if rep.m3:
        fighter, entry = max(rep.m3.items(), key=lambda kv: kv[1]["max_px"])
        observations.append(
            f"M3 根点抖动最大的是 **{fighter}**：max {f(entry['max_px'])} px，RMS {f(entry['rms_px'])} px"
            f"（{entry['n']} 个相邻 tick，最差出现在 tick {entry['worst_tick']}）。"
        )
    if rep.m2["at"]:
        at = rep.m2["at"]
        unit = "render_scale" if at["from"] == at["to"] and has_truth_fields(doc) else "px"
        observations.append(
            f"M2 最大跳变 {f(rep.m2['max_pct'])}%：{at['scenario']} tick {at['tick']}，"
            f"{at['from']}→{at['to']}，{f(at['before'])} → {f(at['after'])} {unit}。"
        )
    if rep.m5:
        worst = min(rep.m5.items(), key=lambda kv: kv[1]["ratio"] if kv[1]["cycles"] > 0 else 9e9)
        if worst[1]["cycles"] > 0:
            if has_truth_fields(doc):
                observations.append(
                    f"M5 步幅比最低的是 **{worst[0]}**：{f(worst[1]['ratio'], 3)}"
                    f"（每循环位移 {f(worst[1]['disp_per_cycle'])} 世界 px ÷ {f(worst[1]['cycles'], 3)} 个实测周期"
                    f" × run_stride_world {f(worst[1]['stride_world'])} px）。"
                )
            else:
                observations.append(
                    f"M5 步幅比（近似）最低的是 **{worst[0]}**：{f(worst[1]['ratio'], 3)}"
                    f"（每循环位移 {f(worst[1]['disp_per_cycle'])} 世界 px ÷ 图中步幅 "
                    f"{f(worst[1]['foot_range_px'] * worst[1]['scale_median'])} px）。"
                )
    if "sep300" in rep.m6 and rep.m6["sep300"]["n"] > 0:
        entry = rep.m6["sep300"]
        observations.append(
            f"M6 屏幕占比 sep300 = {f(entry['median'], 4)}（{f(entry['median'] * VIEW_H, 1)} / {VIEW_H:.0f} px），"
            f"区间 {f(entry['min'], 4)}~{f(entry['max'], 4)}。"
        )
    if observations:
        lines.append("观察点（按数据排序，不含判定）：")
        lines.append("")
        for index, text in enumerate(observations, 1):
            lines.append(f"{index}. {text}")
        lines.append("")

    lines.append("## 2. 验收指标")
    lines.append("")
    metric_table_rows = []
    for metric in metric_rows(rep):
        value = metric.value
        digits = 4 if metric.unit in ("", "ratio") and abs(value or 0) < 2 else 2
        judged = "—"
        if value is not None:
            if metric.band:
                judged = "✓ 带内" if metric.band[0] <= value <= metric.band[1] else "✗ 带外"
            elif metric.key.startswith("M3.") and metric.key.endswith(".max_px"):
                judged = "✓ >10" if value > 10.0 else "✗ ≤10"
        metric_table_rows.append([metric.label, metric.unit or "ratio", direction_text(metric.better), metric.target, f(value, digits), judged])
    lines.append(md_table(["指标", "单位", "方向", "参考目标", "实测", "判定"], metric_table_rows))
    lines.append("")
    lines.append("> 参考目标来自任务书，不在本脚本里调整；「判定」只对带目标带的指标，以及 M3 的基线合理性（>10 px）给 ✓/✗。")
    lines.append("")

    lines.append("## 3. M1 世界身高（躯干基准身高 × render_scale，按场景与动作分组）")
    lines.append("")
    rows = [
        [r["scenario"], r["action"], str(r["count"]), f(r["min"]), f(r["median"]), f(r["max"]), f(r["spread"])]
        for r in rep.m1_rows
    ]
    lines.append(md_table(["场景", "动作", "tick", "min", "中位", "max", "极差"], rows, ["left", "left", "right", "right", "right", "right", "right"]))
    lines.append("")
    lines.append("> 单位：世界 px。站立走的是缩放路径 7（按可见高度夹到目标身高 ±3.5%），跑步走路径 3（每张图集一个固定值），两者不同源。")
    lines.append("")

    lines.append("## 4. M2 帧间跳变（跨动作用中立基准身高，同动作用相邻帧 render_scale）")
    lines.append("")
    at = rep.m2["at"]
    if at:
        lines.append(
            f"最大值 **{f(rep.m2['max_pct'])}%**，出现在 `{at['scenario']}` tick {at['tick']}："
            f"{at['from']} → {at['to']}，M1 {f(at['before'])} → {f(at['after'])} px。"
        )
    else:
        lines.append("没有可用的相邻 tick。")
    lines.append("")
    transition_rows = []
    quiet = 0
    for label, entry in sorted(rep.m2["transitions"].items(), key=lambda kv: -kv[1]["max_pct"]):
        if entry["max_pct"] < 0.01:
            quiet += 1
            continue
        transition_rows.append([label, str(entry["count"]), f(entry["max_pct"]), entry["scenario"], str(entry["tick"])])
    lines.append(md_table(["转换", "次数", "最大跳变 %", "最差场景", "tick"], transition_rows[:16], ["left", "right", "right", "left", "right"]))
    lines.append("")
    if quiet:
        lines.append(f"> 另有 {quiet} 个转换的最大跳变为 0.00%（同一动作内的逐帧缩放抖动小于 0.01%），未列出。")
    lines.append("")
    lines.append("分场景最大值：")
    lines.append("")
    lines.append(
        md_table(
            ["场景", "最大跳变 %"],
            [[name, f(value)] for name, value in sorted(rep.m2["per_scenario"].items(), key=lambda kv: -kv[1])],
            ["left", "right"],
        )
    )
    lines.append("")

    lines.append("## 5. M3 根点抖动（residual = Δroot_screen_x − (Δf.x − Δround(camera)) × zoom）")
    lines.append("")
    lines.append("根点 = 骨盆原点的屏幕投影横坐标；只统计跑步阶段内 tick 连续的行。")
    lines.append("")
    m3_rows = [
        [fighter, str(entry["n"]), f(entry["rms_px"]), f(entry["max_px"]), f_signed(entry["mean_px"]), str(entry["worst_tick"]), f_signed(entry["worst_px"])]
        for fighter, entry in sorted(rep.m3.items())
    ]
    lines.append(md_table(["角色", "样本", "RMS px", "最大 px", "均值 px", "最差 tick", "最差残差"], m3_rows, ["left", "right", "right", "right", "right", "right", "right"]))
    lines.append("")
    if rep.m3:
        vmax = max(entry["max_px"] for entry in rep.m3.values())
        lines.append("```text")
        for fighter, entry in sorted(rep.m3.items()):
            lines.append(f"{fighter:<5} max {entry['max_px']:7.2f} px  {bar(entry['max_px'], vmax)}")
        lines.append("```")
        lines.append("")

    lines.append("## 6. M4 垂直起伏（接地支撑帧脚底屏幕 y 的峰峰值）")
    lines.append("")
    m4_rows = [
        [fighter, str(entry["n"]), f(entry["pp_screen_px"]), f(entry["pp_world_px"]), f(entry["zoom_median"], 4), f(entry["bottom_min"]), f(entry["bottom_max"])]
        for fighter, entry in sorted(rep.m4.items())
    ]
    lines.append(
        md_table(
            ["角色", "样本", "屏幕 px", "世界 px", "中位 zoom", "底边 min", "底边 max"],
            m4_rows,
            ["left", "right", "right", "right", "right", "right", "right"],
        )
    )
    lines.append("")
    lines.append("> 屏幕峰峰值 ÷ 该段 zoom 中位数 = 世界 px。")
    lines.append("")

    lines.append("## 7. M5 步幅比（每循环世界位移 ÷ 实测周期数 ÷ run_stride_world）")
    lines.append("")
    m5_rows = []
    for fighter, entry in sorted(rep.m5.items()):
        m5_rows.append(
            [
                fighter,
                f(entry["ratio"], 3),
                f(entry["disp_total"]),
                f(entry["cycles"], 3),
                f(entry["disp_per_cycle"]),
                f(entry.get("stride_world", entry["foot_range_px"] * entry["scale_median"])),
            ]
        )
    lines.append(
        md_table(
            ["角色", "步幅比", "总位移", "循环数", "每循环位移", "run_stride_world"],
            m5_rows,
            ["left", "right", "right", "right", "right", "right"],
        )
    )
    lines.append("")
    lines.append("> 步幅比 = 每循环世界位移 ÷ run_stride_world；循环数由跑步图集逐格推进量 ÷ 16 得出。")
    lines.append("")

    lines.append("## 8. M6 屏幕占比（包围盒高度 ÷ 视口高度 600 px）")
    lines.append("")
    m6_rows = []
    for key in ("sep120", "sep300", "sep600", "sep900"):
        entry = rep.m6.get(key)
        if not entry:
            continue
        m6_rows.append([key, str(entry["n"]), f(entry["median"], 4), f(entry["min"], 4), f(entry["max"], 4), f(entry["median"] * VIEW_H, 1)])
    lines.append(md_table(["间距", "样本", "中位", "min", "max", "像素高"], m6_rows, ["left", "right", "right", "right", "right", "right"]))
    lines.append("")
    if rep.m6:
        vmax = max(entry["median"] for entry in rep.m6.values())
        lines.append("```text")
        for key in ("sep120", "sep300", "sep600", "sep900"):
            entry = rep.m6.get(key)
            if not entry:
                continue
            lines.append(f"{key:<7} {entry['median']:6.3f}  {bar(entry['median'], vmax)}")
        lines.append("```")
        lines.append("")

    lines.append("## 9. M7 镜头稳定性（S4 静止，逐 tick 差分）")
    lines.append("")
    m7_rows = []
    for key in ("sep120", "sep300", "sep600", "sep900"):
        entry = rep.m7.get(key)
        if not entry:
            continue
        m7_rows.append([key, f(entry["d_camera"], 4), f(entry["d_zoom"], 6), f(entry["settled_d_camera"], 4), f(entry["settled_d_zoom"], 6)])
    lines.append(md_table(["间距", "max 镜头增量", "max 缩放增量", f"稳态 镜头增量（tick≥{SETTLE_TICKS}）", "稳态 缩放增量"], m7_rows, ["left", "right", "right", "right", "right"]))
    lines.append("")
    lines.append(f"四组取大：max |Δcamera| = {f(rep.m7['max_delta_camera'], 4)} 世界 px，max |Δzoom| = {f(rep.m7['max_delta_zoom'], 6)}。")
    lines.append("")
    lines.append(f"> 场景起手的前 {SETTLE_TICKS} 个 tick 镜头本来就在收敛（上表左两列会把它算进去）；稳态两列只看 tick ≥ {SETTLE_TICKS}，用来看动画本身有没有在带镜头。")
    lines.append("")

    lines.append("## 10. 场景明细与曲线")
    lines.append("")
    scene_rows = []
    for name in ordered_scenarios(doc):
        stat = rep.stats.get(name)
        if not stat:
            continue
        action_text = " / ".join(f"{a}×{c}" for a, c in sorted(stat.actions.items(), key=lambda kv: -kv[1])[:4])
        scene_rows.append(
            [
                name,
                str(stat.count),
                f"{stat.tick_first}–{stat.tick_last}",
                action_text,
                str(len(stat.keys)),
                spark(stat.heights, 40),
                spark(stat.bottoms, 40),
            ]
        )
    lines.append(md_table(["场景", "tick", "范围", "动作（前四）", "key 数", "M1 曲线", "底边曲线"], scene_rows))
    lines.append("")
    lines.append("> 曲线按场景自身的最小/最大值归一化，只用于看形状，不能跨行比较高度。")
    lines.append("")

    lines.append("## 11. 契约检查与数据自洽")
    lines.append("")
    lines.append(md_table(["检查项", "结果", "说明"], [[c.name, "✓" if c.ok else "✗", c.detail] for c in rep.checks]))
    lines.append("")
    consistency = rep.consistency
    verdict = "✓" if consistency["max_delta_px"] <= 2.0 else "✗"
    lines.append(
        md_table(
            ["检查项", "结果", "说明"],
            [
                [
                    "包围盒高度 = M1 × zoom",
                    verdict,
                    f"最大偏差 {f(consistency['max_delta_px'], 3)} px（{consistency['at']}，{consistency['n']} 个 tick）；容差 2 px",
                ]
            ],
        )
    )
    lines.append("")

    lines.append("## 12. summary 交叉核对（契约字段 vs 本脚本重算）")
    lines.append("")
    cross_rows = []
    for row in check_contract_summary(rep):
        declared = row.get("declared")
        computed = row.get("computed")
        delta = row.get("delta")
        if declared is None:
            state = "summary 缺失"
        else:
            tol = max(0.02, abs(computed or 0.0) * 0.01)
            state = "一致" if abs(delta or 0.0) <= tol else "不一致"
        cross_rows.append([row["label"], f(declared, 4), f(computed, 4), f_signed(delta, 4) if declared is not None else "—", row["unit"], state])
    lines.append(md_table(["字段", "summary", "重算", "差", "单位", "结果"], cross_rows, ["left", "right", "right", "right", "left", "left"]))
    lines.append("")
    lines.append("> 重算值是按任务书的指标定义从逐 tick 记录算出来的，报告中的指标一律用重算值。")
    lines.append("")

    lines.append("## 13. 复现")
    lines.append("")
    lines.append("```bash")
    lines.append(f"python tools/metrics-report.py {rep.path.as_posix()} --out <输出.md>")
    lines.append(f"python tools/metrics-report.py <基线.json> {rep.path.as_posix()} --out <对比.md>")
    lines.append("```")
    lines.append("")
    lines.append("| 参数 | 作用 |")
    lines.append("| ---- | ---- |")
    lines.append("| `--out FILE` | 写入 Markdown 文件（省略则打到 stdout） |")
    lines.append("| `--png DIR` | 额外出 `metrics-m1-world-height.png` 与 `metrics-m6-screen-ratio.png` |")
    lines.append("| `--strict` | 契约或官方合理性检查失败时返回非 0 退出码（CI 用） |")
    lines.append("")
    return "\n".join(lines)


# --------------------------------------------------------------------------- #
# 对比报告
# --------------------------------------------------------------------------- #


def render_compare(base: Report, cand: Report) -> str:
    base_rows = {metric.key: metric for metric in metric_rows(base)}
    cand_rows = {metric.key: metric for metric in metric_rows(cand)}

    # M2 过渡行按「两边并集」列：只要任一侧 >= 1%，两侧都列出来（另一侧真空缺就显示 —）
    def usable(rep: Report) -> dict[str, dict]:
        return {label: entry for label, entry in rep.m2["transitions"].items() if entry["count"] >= 2}

    base_tr, cand_tr = usable(base), usable(cand)
    for label in sorted(set(base_tr) | set(cand_tr)):
        base_pct = base_tr.get(label, {}).get("max_pct")
        cand_pct = cand_tr.get(label, {}).get("max_pct")
        if max(base_pct or 0.0, cand_pct or 0.0) < 1.0:
            continue
        key = f"M2.transition.{label}"
        if base_pct is not None:
            base_rows[key] = MetricRow(key, f"M2 跳变 · {label}", base_pct, "%", "lower")
        if cand_pct is not None:
            cand_rows[key] = MetricRow(key, f"M2 跳变 · {label}", cand_pct, "%", "lower")
    order: list[str] = []
    for key in base_rows:
        order.append(key)
    for key in cand_rows:
        if key not in order:
            order.append(key)
    # 过渡行统一挪到 M2 最大值那一行后面，别散在表尾
    transition_keys = sorted(key for key in order if key.startswith("M2.transition."))
    order = [key for key in order if not key.startswith("M2.transition.")]
    if "M2.max_jump_pct" in order:
        slot = order.index("M2.max_jump_pct") + 1
        order[slot:slot] = transition_keys
    else:
        order.extend(transition_keys)

    verdicts: dict[str, int] = {"改善 ✓": 0, "恶化 ✗": 0, "持平 =": 0, "新增/缺失": 0, "仅记录": 0, "其他": 0}
    bucket_map = {
        "改善 ✓": "改善 ✓",
        "恶化 ✗": "恶化 ✗",
        "持平 =": "持平 =",
        "入带 ✓": "改善 ✓",
        "出带 ✗": "恶化 ✗",
        "带内 =": "持平 =",
        "带外 —": "其他",
        "—": "仅记录",
        "新增/缺失": "新增/缺失",
    }
    rows: list[list[str]] = []
    for key in order:
        base_metric = base_rows.get(key)
        cand_metric = cand_rows.get(key)
        template = cand_metric or base_metric
        assert template is not None
        base_value = base_metric.value if base_metric else None
        cand_value = cand_metric.value if cand_metric else None
        digits = 4 if template.unit in ("", "ratio") and abs(cand_value or base_value or 0) < 2 else 2
        delta = (cand_value - base_value) if (base_value is not None and cand_value is not None) else None
        rel = (delta / abs(base_value) * 100.0) if (delta is not None and base_value not in (None, 0)) else None
        verdict = judge(template.better, base_value, cand_value, template.band)
        verdicts[bucket_map.get(verdict, "其他")] += 1
        rows.append(
            [
                template.label,
                f(base_value, digits),
                f(cand_value, digits),
                f_signed(delta, digits) if delta is not None else "—",
                f_pct(rel) if rel is not None else "—",
                template.unit or "—",
                verdict,
            ]
        )

    official_base = official_checks(base)
    official_cand = official_checks(cand)

    lines: list[str] = []
    lines.append(f"# 指标对比表 · {base.path.name} → {cand.path.name}")
    lines.append("")

    meta = base.doc.get("meta") if isinstance(base.doc.get("meta"), dict) else {}
    meta_b = cand.doc.get("meta") if isinstance(cand.doc.get("meta"), dict) else {}
    lines.append(
        md_table(
            ["项目", "基线", "现测"],
            [
                ["数据文件", f"`{base.path.as_posix()}`", f"`{cand.path.as_posix()}`"],
                ["commit", str(meta.get("commit", "—")), str(meta_b.get("commit", "—"))],
                ["tag", str(meta.get("tag", "—")), str(meta_b.get("tag", "—"))],
                ["数据生成时间", str(meta.get("generated_at", "—")), str(meta_b.get("generated_at", "—"))],
                ["报告生成时间", datetime.now().isoformat(timespec="seconds"), "（同一份报告）"],
                ["场景数 / tick 总数", f"{base.scenario_count} / {base.tick_count}", f"{cand.scenario_count} / {cand.tick_count}"],
            ],
        )
    )
    lines.append("")

    lines.append("## 1. 结论速览")
    lines.append("")
    lines.append(
        md_table(
            ["项目", "数量"],
            [
                ["改善 ✓", str(verdicts["改善 ✓"])],
                ["恶化 ✗", str(verdicts["恶化 ✗"])],
                ["持平 =", str(verdicts["持平 ="])],
                ["新增/缺失", str(verdicts["新增/缺失"])],
                ["仅记录（无方向）", str(verdicts["仅记录"])],
                ["其他", str(verdicts["其他"])],
            ],
        )
    )
    lines.append("")
    lines.append("官方合理性检查（基线 → 现测）：")
    lines.append("")
    lines.append(
        md_table(
            ["检查项", "基线", "现测"],
            [[b.name, ("✓ " if b.ok else "✗ ") + b.detail, ("✓ " if c.ok else "✗ ") + c.detail] for b, c in zip(official_base, official_cand)],
        )
    )
    lines.append("")

    worsened = [row for row in rows if row[6] == "恶化 ✗"]
    improved = [row for row in rows if row[6] == "改善 ✓"]
    if worsened:
        lines.append("恶化的指标（按增量绝对值排序）：")
        lines.append("")
        for row in worsened[:10]:
            lines.append(f"- {row[0]}：{row[1]} → {row[2]}（{row[3]}，{row[4]}）")
        lines.append("")
    if improved:
        lines.append("改善的指标（前 10）：")
        lines.append("")
        for row in improved[:10]:
            lines.append(f"- {row[0]}：{row[1]} → {row[2]}（{row[3]}，{row[4]}）")
        lines.append("")

    lines.append("## 2. 逐项对比")
    lines.append("")
    lines.append(md_table(["指标", "基线", "现测", "增量", "增量 %", "单位", "判定"], rows, ["left", "right", "right", "right", "right", "left", "left"]))
    lines.append("")
    lines.append("> 判定规则：lower 增量 < −0.5% 记改善、> +0.5% 记恶化；higher 相反；target1/target0 比较与目标值的距离；band 比较是否落在目标带内。")
    lines.append("")

    lines.append("## 3. 场景结构差异")
    lines.append("")
    names = []
    for name in ordered_scenarios(base.doc):
        names.append(name)
    for name in ordered_scenarios(cand.doc):
        if name not in names:
            names.append(name)
    scene_rows = []
    for name in names:
        a = base.stats.get(name)
        b = cand.stats.get(name)
        a_tick = a.count if a else 0
        b_tick = b.count if b else 0
        a_actions = "/".join(sorted(a.actions)) if a and a.actions else "—"
        b_actions = "/".join(sorted(b.actions)) if b and b.actions else "—"
        a_keys = set(a.keys) if a else set()
        b_keys = set(b.keys) if b else set()
        key_diff = "同" if a_keys == b_keys else f"+{len(b_keys - a_keys)}/−{len(a_keys - b_keys)}"
        scene_rows.append([name, str(a_tick), str(b_tick), f_signed(b_tick - a_tick, 0) if a_tick and b_tick else "—", a_actions, b_actions, key_diff])
    lines.append(md_table(["场景", "基线 tick", "现测 tick", "Δ", "基线动作", "现测动作", "图集 key"], scene_rows))
    lines.append("")

    added_keys = sorted({k for s in cand.stats.values() for k in s.keys} - {k for s in base.stats.values() for k in s.keys})
    removed_keys = sorted({k for s in base.stats.values() for k in s.keys} - {k for s in cand.stats.values() for k in s.keys})
    lines.append("图集 key 变化：")
    lines.append("")
    lines.append(f"- 新增：{', '.join(f'`{k}`' for k in added_keys) if added_keys else '无'}")
    lines.append(f"- 消失：{', '.join(f'`{k}`' for k in removed_keys) if removed_keys else '无'}")
    lines.append("")

    lines.append("## 4. 契约检查")
    lines.append("")
    check_rows = []
    for label, rep in (("基线", base), ("现测", cand)):
        for check in rep.checks:
            check_rows.append([label, check.name, "✓" if check.ok else "✗", check.detail])
    lines.append(md_table(["文件", "检查项", "结果", "说明"], check_rows))
    lines.append("")
    lines.append(f"- 基线包围盒自洽最大偏差：{f(base.consistency['max_delta_px'], 3)} px")
    lines.append(f"- 现测包围盒自洽最大偏差：{f(cand.consistency['max_delta_px'], 3)} px")
    lines.append("")

    lines.append("## 5. 复现")
    lines.append("")
    lines.append("```bash")
    lines.append(f"python tools/metrics-report.py {base.path.as_posix()} {cand.path.as_posix()}")
    lines.append("```")
    lines.append("")
    return "\n".join(lines)


# --------------------------------------------------------------------------- #
# 可选图表
# --------------------------------------------------------------------------- #


def write_charts(reports: list[Report], outdir: Path) -> list[Path]:
    try:
        import matplotlib

        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib 不可用，跳过 --png 图表", file=sys.stderr)
        return []

    outdir.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []

    # 图表里有中文标签，先挑一个系统里真实存在的 CJK 字体，避免画出方块
    from matplotlib import font_manager

    available = {entry.name for entry in font_manager.fontManager.ttflist}
    for candidate in ("Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Source Han Sans SC", "WenQuanYi Zen Hei"):
        if candidate in available:
            plt.rcParams["font.sans-serif"] = [candidate, "DejaVu Sans"]
            break
    plt.rcParams["axes.unicode_minus"] = False

    # 图 1：按角色分组的动作身高中位数（站立 vs 走 的落差就是 M2 的根）
    action_order = ["站立", "走", "跑", "跳", "普攻", "被打"]
    fighters = [name.partition("_")[2] for name in ordered_scenarios(reports[0].doc) if name.startswith("S1_")]
    series: list[tuple[str, dict[str, dict[str, list[float]]]]] = []
    for rep in reports:
        per_fighter: dict[str, dict[str, list[float]]] = {fighter: {} for fighter in fighters}
        for row in rep.m1_rows:
            if row["scenario"].startswith("S4_"):  # S4 是固定取景，人物会被整体缩放
                continue
            fighter = scenario_fighter(row["scenario"])
            if fighter not in per_fighter:
                continue
            per_fighter[fighter].setdefault(row["action"], []).append(row["median"])
        series.append((rep.path.name, per_fighter))
    seen = {action for _, per_fighter in series for per in per_fighter.values() for action in per}
    actions = [action for action in action_order if action in seen] or action_order

    fig, ax = plt.subplots(figsize=(8, 3.8))
    palette = ["#2f6fb5", "#d4712f", "#4f8f4f"]
    width = 0.36
    ticks: list[float] = []
    plotted: list[float] = []
    for fighter_index, fighter in enumerate(fighters):
        base = fighter_index * (len(actions) + 1.6)
        for action_index, action in enumerate(actions):
            for rep_index, (label, per_fighter) in enumerate(series):
                heights = per_fighter.get(fighter, {}).get(action)
                if not heights:
                    continue
                value = statistics.median(heights)
                plotted.append(value)
                x = base + action_index + (rep_index - (len(series) - 1) / 2.0) * width
                ax.bar(x, value, width=width, color=palette[rep_index % len(palette)], edgecolor="white", linewidth=0.6)
                if len(series) > 1:
                    ax.annotate(f"{value:.1f}", (x, value), ha="center", va="bottom", fontsize=5.5, rotation=90)
            ticks.append(base + action_index)
    ax.set_xticks(ticks)
    ax.set_xticklabels([action for _ in fighters for action in actions], fontsize=7)
    ax.set_ylabel("world height (px)")
    ax.set_title("M1 世界身高中位数 · 按角色与动作（纵轴裁剪，非 0 起点）")
    if plotted:  # 柱子都从 0 起会看不出差别，这里裁到数据附近
        low, high = min(plotted), max(plotted)
        pad = max(0.6, (high - low) * 0.45)
        ax.set_ylim(low - pad, high + pad)
    from matplotlib.patches import Patch

    ax.legend(
        handles=[Patch(facecolor=palette[i % len(palette)], label=label) for i, (label, _) in enumerate(series)],
        fontsize=7,
    )
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    path = outdir / "metrics-m1-world-height.png"
    fig.savefig(path, dpi=120)
    plt.close(fig)
    written.append(path)

    fig, ax = plt.subplots(figsize=(6, 3.2))
    labels = ["sep120", "sep300", "sep600", "sep900"]
    width = 0.8 / max(1, len(reports))
    ax.axhspan(0.17, 0.19, color="green", alpha=0.08, label="目标带 0.17~0.19")
    for index, rep in enumerate(reports):
        values = [rep.m6.get(key, {}).get("median", 0.0) for key in labels]
        positions = [i + index * width - 0.4 + width / 2 for i in range(len(labels))]
        bars = ax.bar(positions, values, width=width, label=rep.path.name)
        for rect, value in zip(bars, values):
            ax.annotate(f"{value:.3f}", (rect.get_x() + rect.get_width() / 2, value), ha="center", va="bottom", fontsize=6)
    ax.axhline(0.17, linestyle="--", linewidth=0.8, color="gray")
    ax.axhline(0.19, linestyle="--", linewidth=0.8, color="gray")
    ax.set_xticks(range(len(labels)))
    ax.set_xticklabels(labels)
    ax.set_ylim(0.0, 0.24)
    ax.set_ylabel("screen height ratio")
    ax.legend(fontsize=7)
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    path = outdir / "metrics-m6-screen-ratio.png"
    fig.savefig(path, dpi=120)
    plt.close(fig)
    written.append(path)
    return written


# --------------------------------------------------------------------------- #
# 入口
# --------------------------------------------------------------------------- #


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="把 qa-locomotion.gd 的测量 JSON 汇总成 Markdown 体检表；给两个 JSON 时输出逐项对比表。",
    )
    parser.add_argument("inputs", nargs="+", metavar="JSON", help="一个文件出体检表，两个文件出对比表")
    parser.add_argument("--out", metavar="FILE", help="写入文件（默认打到 stdout）")
    parser.add_argument("--png", metavar="DIR", help="额外输出 PNG 曲线到该目录（需要 matplotlib）")
    parser.add_argument("--strict", action="store_true", help="契约检查或官方合理性检查失败时返回退出码 1")
    args = parser.parse_args(argv)

    if len(args.inputs) > 2:
        parser.error("最多两个输入文件")

    paths = [Path(item).expanduser() for item in args.inputs]
    reports: list[Report] = []
    for path in paths:
        if not path.exists():
            print(f"找不到文件：{path}", file=sys.stderr)
            return 2
        try:
            reports.append(build_report(load_document(path), path))
        except (json.JSONDecodeError, ValueError, UnicodeDecodeError) as error:
            print(f"读不了 {path}：{error}", file=sys.stderr)
            return 2

    if len(reports) == 1:
        markdown = render_single(reports[0])
    else:
        markdown = render_compare(reports[0], reports[1])

    if args.out:
        out_path = Path(args.out).expanduser()
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(markdown, encoding="utf-8")
        print(f"已写入 {out_path}", file=sys.stderr)
    else:
        try:
            sys.stdout.reconfigure(encoding="utf-8")
        except (AttributeError, ValueError):
            pass
        print(markdown)

    if args.png:
        for path in write_charts(reports, Path(args.png).expanduser()):
            print(f"图表 {path}", file=sys.stderr)

    failed = False
    for rep in reports:
        if not all(check.ok for check in rep.checks) or not all(check.ok for check in official_checks(rep)):
            failed = True
    return 1 if (args.strict and failed) else 0


if __name__ == "__main__":
    raise SystemExit(main())
