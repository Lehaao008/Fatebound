"""Rasterize a palette-preserving sprint calibration from the staged T1 atlases.

The guides locate boot, collar, belt, and forward hand on the unscaled source.
Only the belt-relative raster is warped. Landmarks follow the same transform.
"""
import argparse
import importlib.util
import json
from pathlib import Path

import numpy as np
from PIL import Image

SPEC = importlib.util.spec_from_file_location("measure", Path(__file__).with_name("measure-stage12-bnb.py"))
measure = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(measure)

# y coordinates of the actual belt and collar, traced against the native source grid.
COLLAR = {
    "bnb-run": [(148,120),(157,121),(155,121),(155,121),(151,121),(159,122),(148,123),(151,120),
                (151,122),(156,121),(155,123),(156,121),(151,120),(155,122),(151,123),(151,121)],
    "bnb2-run": [(161,140),(162,141),(163,140),(163,140),(166,139),(169,141),(166,144),(166,140),
                 (163,141),(165,144),(169,143),(168,141),(166,141),(171,145),(171,146),(168,141)],
    "bnb-move-trans": [(146,119),(155,122),(160,129),(160,127),(165,129),(169,126),(162,126),(159,139),
                       (161,142),(155,124),(146,115),(147,110),(146,113),(146,115),(147,118),(147,119)],
    "bnb2-move-trans": [(128,121),(144,128),(157,133),(167,137),(166,139),(173,145),(172,149),(174,150),
                        (171,151),(150,143),(146,134),(148,134),(138,126),(135,124),(131,126),(129,126)],
}
BELT = {
    "bnb-run": [(125,151),(132,152),(133,152),(132,152),(126,152),(137,152),(127,153),(127,151),
                (127,153),(132,151),(132,154),(134,151),(124,152),(136,152),(128,153),(132,152)],
    "bnb2-run": [(139,162),(142,162),(145,163),(144,162),(144,162),(146,164),(145,164),(143,162),
                 (145,164),(147,165),(148,163),(146,163),(146,163),(151,164),(149,165),(150,164)],
    "bnb-move-trans": [(145,149),(146,149),(137,156),(141,155),(143,158),(133,153),(131,155),(142,164),
                       (140,163),(141,151),(141,149),(143,146),(145,148),(141,146),(141,149),(142,149)],
    "bnb2-move-trans": [(130,150),(133,151),(138,154),(143,160),(149,162),(146,160),(146,162),(144,165),
                        (142,169),(137,167),(133,157),(134,151),(138,153),(132,150),(129,150),(128,150)],
}
FRONT_HAND = {
    "bnb": [(181,129),(189,129),(190,122),(190,122),(182,123),(191,128),(182,128),(183,126),
            (181,128),(190,128),(190,127),(190,124),(182,123),(193,128),(181,128),(181,128)],
    "bnb2": [(188,148),(188,148),(189,148),(191,145),(189,145),(190,146),(191,149),(190,146),
             (188,149),(188,152),(192,149),(190,143),(190,144),(191,145),(190,146),(189,148)],
}
# Extra native heel depths for the grounded transition poses.
HEEL_Y = {
    "bnb-move-trans": [239,237,235,240,240,240,240,240,240,239,239,240,239,239,239,240],
    "bnb2-move-trans": [240,240,239,240,239,240,240,240,240,240,240,240,240,240,240,240],
}
TRANS_TRAVEL = {
    "bnb": [165,155,140,120,100,94,137,171,155,139,121,101,158,143,123,99],
    "bnb2": [158,149,138,119,104,92,146,171,154,132,117,104,151,143,123,96],
}


def calibrate(image, form, action, index):
    key = f"{form}-{action}"
    source = np.asarray(image)
    solid = source[:, :, 3] > 32
    bounds = measure.bounds(solid)
    top, bottom = bounds[1], bounds[3] - 1
    belt_x, belt_y = measure.nearest(solid, *BELT[key][index])
    neck_x, neck_y = measure.nearest(solid, *COLLAR[key][index])
    flying = action == "run" and index % 8 >= 5
    root_y = 233 if flying else 240
    belt_target_y = 156 if form == "bnb" else 163
    belt_target_y += [-1,1,2,2,0,-1,-2,-2][index % 8]
    if flying:
        belt_target_y -= 5
    height = min(168, max(150, bottom - top + 1))
    target_top = root_y - height + 1
    before_x = measure.RUN_SUPPORT[form][index] if action == "run" else measure.TRANS_SUPPORT[form][index]
    before_y = bottom if action == "run" else HEEL_Y[key][index]

    if before_x is None:
        before_x = measure.nearest(solid & (measure.Y == bottom), 128, bottom)[0]
    foot_x, foot_y = measure.nearest(solid, before_x, before_y)
    if action == "run":
        foot_target_x = 128 + round((foot_x - 128) * (0.70 if form == "bnb" else 0.76))
    else:
        foot_target_x = TRANS_TRAVEL[form][index]
    # Real contacts are pinned to the bottom row. The few source poses whose front
    # sole sits above a trailing boot are aligned by shearing only the lower leg band.
    gait_height = np.interp(np.arange(256), [target_top, belt_target_y, root_y], [top, belt_y, bottom])
    gait_height[:target_top] = np.arange(target_top) - target_top + top
    gait_height[root_y + 1:] = np.arange(root_y + 1, 256) - root_y + bottom
    neck_target_y = float(np.interp(neck_y, [top, belt_y, bottom], [target_top, belt_target_y, root_y]))
    lean = 0.42 if action == "run" else 0.36
    if action == "move-trans" and index in (0, 1, 10, 11, 12, 13, 14, 15):
        lean = 0.27
    neck_target_x = 128 + round(max(10, belt_target_y - neck_target_y) * lean)
    shoulder_shift = neck_target_x - neck_x
    hip_shift = 128 - belt_x
    heel_shift = foot_target_x - foot_x
    hand_x, hand_y = measure.nearest(solid, *FRONT_HAND[form][index]) if action == "run" else (0,0)
    hand_u = float(np.interp(hand_y, [top, belt_y, bottom], [target_top, belt_target_y, root_y]))
    forward_swing = [-4,3,7,5,0,-6,-7,-4][index % 8]
    out = np.zeros_like(source)
    for y in range(256):
        if y < target_top or y > root_y:
            continue
        shift = np.interp(y, [neck_target_y, belt_target_y, root_y], [shoulder_shift, hip_shift, heel_shift])
        sy = round(gait_height[y])
        if not 0 <= sy < 256:
            continue
        row = np.flatnonzero(solid[sy])
        if len(row):
            shift = np.clip(shift, 8 - row[0], 247 - row[-1])
        raw_x = np.arange(256) - shift
        if action == "run":
            arm_weight = np.clip(1.0 - np.abs(raw_x - hand_x) / 24.0, 0.0, 1.0)
            arm_weight *= max(0.0, 1.0 - abs(y - hand_u) / 24.0)
            raw_x -= arm_weight * forward_swing
        xs = np.rint(raw_x).astype(int)
        if foot_y < bottom and y >= root_y - 12:
            start = root_y - 12
            sign = -1 if foot_target_x < 128 else 1
            for x in range(256):
                src_x = xs[x]
                if not 0 <= src_x < 256:
                    continue
                influence = max(0.0, 1.0 - abs(src_x - foot_x) / 30.0)
                dy = round((bottom - foot_y) * (y - start) / 12.0 * influence)
                scan_y = sy - dy + (1 if sign * (src_x - foot_x) < -37 and y >= root_y - 1 else 0)
                if scan_y < 256:
                    out[y, x] = source[scan_y, src_x]
        else:
            valid = (xs >= 0) & (xs < 256)
            out[y, valid] = source[sy, xs[valid]]
    revised = Image.fromarray(out)
    mark = measure.measure(revised, action, form, index)
    mask = out[:, :, 3] > 32
    left, top, right, bottom = measure.bounds(mask)
    actual_floor = bottom - 1
    leather = mask & (out[:, :, :3].max(axis=2) < 90)
    sole = leather & (measure.Y == actual_floor)
    foot = measure.nearest(sole if sole.any() else mask & (measure.Y == actual_floor), foot_target_x, actual_floor)
    neck = measure.nearest(mask, neck_target_x, neck_target_y)
    pelvis = measure.nearest(mask, 128, belt_target_y)
    mark.update(foot_anchor=foot, foot=foot, contact_foot=None if flying else foot,
                neck=neck, pelvis=pelvis, torso=pelvis)
    if action == "run":
        hand_shift = np.interp(hand_u, [neck_target_y, belt_target_y, root_y], [shoulder_shift, hip_shift, heel_shift])
        hand = measure.nearest(mask, hand_x + hand_shift + forward_swing, hand_u)
        mark.update(palm=hand, hand=hand)
    colors = np.unique(out[mask], axis=0)
    if len(colors) > 112 or ((out[:, :, 3] > 0) & (out[:, :, 3] < 25)).any():
        raise ValueError(f"{key}/{index}: palette or alpha regression")
    return revised, mark


def main():
    opts = argparse.ArgumentParser(description=__doc__)
    opts.add_argument("source", type=Path, help="T1 sprites folder")
    source = opts.parse_args().source
    for form in ("bnb", "bnb2"):
        for action in ("run", "move-trans"):
            name = f"E-{form}-{action}"
            with Image.open(source / (name + ".png")) as raw:
                original = list(measure.frames(raw.convert("RGBA")))
            record = []
            atlas = Image.new("RGBA", (1024, 1024))
            for index, frame in enumerate(original):
                calibrated, mark = calibrate(frame, form, action, index)
                atlas.paste(calibrated, ((index % 4) * 256, (index // 4) * 256))
                record.append(mark)
            path = measure.ATLAS / (name + ".png")
            atlas.save(path, optimize=True)
            mark_path = measure.ROOT / "data/landmarks" / (name + ".json")
            mark_path.write_text(json.dumps(dict(cell=256, frames=16, sha256=measure.hashlib.sha256(path.read_bytes()).hexdigest(),
                                                 landmarks=record), separators=(",", ":")) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
