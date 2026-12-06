#!/usr/bin/env python3
"""生成 metrics-report.py 用的合成契约样本（不是测量结果）。

真实数据由 T1 前半的 `tools/qa-locomotion.gd` 采出 `handoff/T1/baseline.json`。
T1 前半没跑之前，用这两个文件验证 `tools/metrics-report.py` 的单文件与双文件模式：

    synthetic-fixture.json        按 Stage5D 现状捏的数值：站立与跑步缩放不同源、
                                  foot_anchor 前后脚跳、M6 约 0.17~0.19
    synthetic-fixture-after.json  假设 T4（按距离推进）+ T5（缩小人物）做完后的数值

两份文件的 meta.tag 都写成 `synthetic-fixture`，不要当成实测基线。
"""

from __future__ import annotations

import json
import math
import random
from datetime import datetime
from pathlib import Path

TAU = math.tau
GROUND = 502.0
FIELD = Path(__file__).resolve().parent

FIGHTERS = {
    "fy": {"visible_height": 169.0, "target_height": 120.0},
    "lg": {"visible_height": 175.0, "target_height": 122.0},
    "lg3": {"visible_height": 176.0, "target_height": 122.0},
}

FOOT_X = {
    "fy": [143, 77, 78, 76, 73, 149, 144, 154, 73, 80, 145, 150, 76, 74, 78, 146],
    "lg": [66, 176, 80, 168, 74, 170, 90, 150, 66, 172, 84, 164, 78, 168, 88, 156],
    "lg3": [70, 172, 82, 166, 76, 168, 92, 148, 72, 170, 86, 162, 80, 166, 90, 152],
}

ACTION_ATLAS = {"站立": "idle", "普攻": "atk1", "跳": "jump", "被打": "hit"}


def zoom_for_separation(sep: float) -> float:
    near, far, start, span = 0.94, 0.85, 260.0, 860.0
    t = max(0.0, min(1.0, (sep - start) / span))
    return near + (far - near) * t


def record(tick, x, y, action, key, cell, foot, scale, visible_height, zoom, camera, camera_y=0.0):
    sx = 400.0 + (x - camera) * zoom
    sy = GROUND + (y - camera_y - 22.0) * zoom
    height_px = visible_height * scale * zoom
    width_px = height_px * 0.42
    center_x = sx + (128.0 - foot[0]) * scale
    bottom = sy - (foot[1] - 216.0) * scale * zoom
    return {
        "tick": tick,
        "x": round(x, 3),
        "y": round(y, 3),
        "action": action,
        "key": key,
        "cell": cell,
        "foot": [round(foot[0], 1), round(foot[1], 1)],
        "render_scale": round(scale, 4),
        "visible_height": round(visible_height, 1),
        "zoom_factor": round(zoom, 4),
        "camera": round(camera, 3),
        "camera_y": round(camera_y, 3),
        "bbox_screen": [round(center_x - width_px / 2, 2), round(bottom - height_px, 2), round(width_px, 2), round(height_px, 2)],
    }


def idle_scale(fighter: str, improved: bool, rng: random.Random) -> float:
    data = FIGHTERS[fighter]
    base = data["target_height"] / data["visible_height"]
    wobble = 0.0 if improved else rng.uniform(-0.012, 0.012)  # 路径 7 的 ±3.5% 夹取
    return base * (1.0 + wobble)


def run_scale(fighter: str, improved: bool) -> float:
    data = FIGHTERS[fighter]
    if improved:
        return data["target_height"] / data["visible_height"]  # T5 之后与站立同源
    return data["target_height"] / data["visible_height"] * 0.93  # 路径 3：每张图集一个固定值


def foot_for(fighter: str, cell: int, improved: bool):
    if improved:
        # T4：按距离推进，着地点随循环平滑移动
        phase = cell / 16.0
        return [128.0 + 34.0 * math.sin(TAU * phase), 216.0 - 4.0 * math.sin(TAU * cell / 8.0)]
    xs = FOOT_X[fighter]
    return [float(xs[cell % len(xs)]), 216.0 - 4.0 * math.sin(TAU * cell / 8.0)]


def s1(fighter: str, improved: bool, rng: random.Random):
    data = FIGHTERS[fighter]
    zoom = 0.94
    x, camera, tick = 400.0, 400.0, 0
    rows = []
    scale_idle = idle_scale(fighter, improved, rng)
    scale_run = run_scale(fighter, improved)

    for _ in range(60):  # idle 60
        camera += (x - camera) * 0.16
        rows.append(record(tick, x, 0.0, "站立", f"stage4b/E-{fighter}-idle", 0, [128.0, 216.0], scale_idle, data["visible_height"], zoom, camera))
        tick += 1
    for direction, length in ((1.0, 120), (0.0, 30), (-1.0, 120), (0.0, 30)):
        cell = 0
        for step in range(length):
            if direction:
                x += 12.0 * direction
                foot = foot_for(fighter, (step // 2) % 16, improved)  # run_frame_ticks=2
                rows.append(record(tick, x, 0.0, "走", f"stage5c/E-{fighter}-run", (step // 2) % 16, foot, scale_run, data["visible_height"], zoom, camera))
            else:
                rows.append(record(tick, x, 0.0, "站立", f"stage4b/E-{fighter}-idle", 0, [128.0, 216.0], scale_idle, data["visible_height"], zoom, camera))
            tick += 1
            camera += (x - camera) * 0.16
    return rows


def s2(fighter: str, improved: bool, rng: random.Random):
    data = FIGHTERS[fighter]
    zoom = 0.90
    x, camera, tick = 500.0, 500.0, 0
    script = ["站立", "普攻", "普攻", "普攻", "跳", "站立", "普攻", "被打", "站立", "普攻"] * 4
    rows = []
    scale_idle = idle_scale(fighter, improved, rng)
    for action in script:
        for i in range(5):
            camera += (x - camera) * 0.16
            jump = 26.0 * math.sin(math.pi * i / 4.0) if action == "跳" else 0.0
            scale = scale_idle
            if action == "跳":
                scale *= 1.0 + 0.03 * math.sin(math.pi * i / 4.0)  # 跳跃时临时改缩放的余量
            key = f"stage4b/E-{fighter}-{ACTION_ATLAS.get(action, 'idle')}"
            rows.append(record(tick, x, jump, action, key, i % 16, [128.0, 216.0], scale, data["visible_height"], zoom, camera))
            tick += 1
    return rows


def s3(fighter: str, forward: bool, improved: bool, rng: random.Random):
    data = FIGHTERS[fighter]
    zoom = 0.92
    x, camera, tick = 600.0, 600.0, 0
    rows = []
    scale_idle = idle_scale(fighter, improved, rng)
    for step in range(100):
        if step < 10 or step >= 70:
            action, y, key = "站立", 0.0, f"stage4b/E-{fighter}-idle"
            scale = scale_idle
        else:
            phase = (step - 10) / 60.0
            y = 48.0 * math.sin(math.pi * phase)
            action, key = "跳", f"stage4b/E-{fighter}-jump"
            scale = scale_idle * (1.0 + 0.03 * math.sin(math.pi * phase))
            if forward:
                x += 5.0
        camera += (x - camera) * 0.16
        rows.append(record(tick, x, y, action, key, 0, [128.0, 216.0], scale, data["visible_height"], zoom, camera))
        tick += 1
    return rows


def s4(fighter: str, sep: float, improved: bool, rng: random.Random):
    data = FIGHTERS[fighter]
    zoom_target = zoom_for_separation(sep)
    center = 700.0
    camera = center - 25.0
    zoom = 0.93
    # T4/T5 改的是「缩放从哪来」，不该动取景：所以两份样本的 M6 应当一致
    scale = idle_scale(fighter, improved, rng)
    rows = []
    for tick in range(120):
        camera += (center - camera) * 0.16
        zoom += (zoom_target - zoom) * 0.06
        rows.append(record(tick, center, 0.0, "站立", f"stage4b/E-{fighter}-idle", 0, [128.0, 216.0], scale, data["visible_height"], zoom, camera))
    return rows


def build(improved: bool) -> dict:
    rng = random.Random(7 if not improved else 11)
    scenarios = {}
    for fighter in ("fy", "lg", "lg3"):
        scenarios[f"S1_{fighter}"] = s1(fighter, improved, rng)
    for fighter in ("fy", "lg"):
        scenarios[f"S2_{fighter}"] = s2(fighter, improved, rng)
    scenarios["S3_idle_jump"] = s3("fy", False, improved, rng)
    scenarios["S3_fwd_jump"] = s3("fy", True, improved, rng)
    for sep in (120, 300, 600, 900):
        scenarios[f"S4_sep{sep}"] = s4("fy", float(sep), improved, rng)
    return {
        "meta": {
            "commit": "synthetic-fixture",
            "tag": "synthetic-fixture",
            "generated_at": datetime.now().isoformat(timespec="seconds"),
        },
        "scenarios": {name: scenarios[name] for name in (
            "S1_fy", "S1_lg", "S1_lg3", "S2_fy", "S2_lg",
            "S3_idle_jump", "S3_fwd_jump",
            "S4_sep120", "S4_sep300", "S4_sep600", "S4_sep900",
        )},
        "summary": {},
    }


# ---- summary：按任务书的定义独立算一遍，用来验证 metrics-report.py 的重算 ----

def world_height(rec):
    return rec["visible_height"] * rec["render_scale"]


def bbox(rec):
    return rec["bbox_screen"]


def summarize(doc: dict) -> dict:
    import statistics

    by_action = {}
    for rows in doc["scenarios"].values():
        for rec in rows:
            by_action.setdefault(rec["action"], []).append(world_height(rec))
    m1 = {"by_action": {}}
    for action, values in by_action.items():
        m1["by_action"][action] = {"min": round(min(values), 3), "max": round(max(values), 3), "median": round(statistics.median(values), 3)}

    max_pct, transitions = 0.0, {}
    for rows in doc["scenarios"].values():
        for prev, cur in zip(rows, rows[1:]):
            if cur["tick"] - prev["tick"] != 1:
                continue
            before, after = world_height(prev), world_height(cur)
            pct = abs(after - before) / before * 100.0
            label = f"{prev['action']}→{cur['action']}"
            transitions[label] = max(transitions.get(label, 0.0), round(pct, 3))
            max_pct = max(max_pct, pct)

    m3 = {}
    for fighter in ("fy", "lg", "lg3"):
        rows = doc["scenarios"][f"S1_{fighter}"]
        residuals = []
        for prev, cur in zip(rows, rows[1:]):
            if prev["action"] != "走" or cur["action"] != "走" or cur["tick"] - prev["tick"] != 1:
                continue
            d_root = (bbox(cur)[0] + bbox(cur)[2] / 2) - (bbox(prev)[0] + bbox(prev)[2] / 2)
            residuals.append(d_root - (cur["x"] - prev["x"]) * cur["zoom_factor"])
        rms = math.sqrt(sum(r * r for r in residuals) / len(residuals)) if residuals else 0.0
        m3[fighter] = {"rms_px": round(rms, 3), "max_px": round(max(abs(r) for r in residuals) if residuals else 0.0, 3)}

    m4 = {}
    for fighter in ("fy", "lg", "lg3"):
        rows = [rec for rec in doc["scenarios"][f"S1_{fighter}"] if rec["action"] == "走"]
        bottoms = [bbox(rec)[1] + bbox(rec)[3] for rec in rows]
        zoom = statistics.median(rec["zoom_factor"] for rec in rows)
        m4[f"{fighter}_world_pp"] = round((max(bottoms) - min(bottoms)) / zoom, 3)

    m5 = {}
    for fighter in ("fy", "lg", "lg3"):
        rows = [rec for rec in doc["scenarios"][f"S1_{fighter}"] if rec["action"] == "走"]
        foot_range = max(r["foot"][0] for r in rows) - min(r["foot"][0] for r in rows)
        scale = statistics.median(r["render_scale"] for r in rows)
        cycles = len(rows) / 32.0  # 240 跑步 tick ÷ 32 tick/循环
        disp = sum(abs(b["x"] - a["x"]) for a, b in zip(rows, rows[1:]) if b["tick"] - a["tick"] == 1)
        m5[f"{fighter}_stride_ratio_approx"] = round((disp / cycles) / (foot_range * scale), 3)
    m5["note"] = "approx using foot_anchor range before T3 contact"

    m6 = {}
    for sep in (120, 300, 600, 900):
        heights = [bbox(rec)[3] for rec in doc["scenarios"][f"S4_sep{sep}"]]
        m6[f"sep{sep}"] = round(statistics.median(heights) / 600.0, 4)

    d_camera, d_zoom = 0.0, 0.0
    for sep in (120, 300, 600, 900):
        rows = doc["scenarios"][f"S4_sep{sep}"]
        for prev, cur in zip(rows, rows[1:]):
            if cur["tick"] - prev["tick"] != 1:
                continue
            d_camera = max(d_camera, abs(cur["camera"] - prev["camera"]))
            d_zoom = max(d_zoom, abs(cur["zoom_factor"] - prev["zoom_factor"]))

    return {
        "M1": m1,
        "M2": {"max_jump_pct": round(max_pct, 3), "transitions": transitions},
        "M3": m3,
        "M4": m4,
        "M5": m5,
        "M6": m6,
        "M7": {"max_delta_camera": round(d_camera, 4), "max_delta_zoom": round(d_zoom, 6)},
    }


def main() -> None:
    for improved, name in ((False, "synthetic-fixture.json"), (True, "synthetic-fixture-after.json")):
        doc = build(improved)
        tag = "synthetic-fixture-after" if improved else "synthetic-fixture"
        doc["meta"]["tag"] = tag
        doc["meta"]["commit"] = tag
        doc["summary"] = summarize(doc)
        (FIELD / name).write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"{name}: {len(doc['scenarios'])} 场景 / {sum(len(v) for v in doc['scenarios'].values())} tick")


if __name__ == "__main__":
    main()
