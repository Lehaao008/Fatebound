"""Validate W1 sprite atlases and export their run cycles. Requires Pillow."""
import json
import math
from itertools import groupby
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
FORMS = {"fy": 176, "fy2": 176, "lg": 181, "lg2": 181, "lg3": 181}


def check(ok, context, message):
    if not ok:
        raise ValueError(f"{context}: {message}")


def validate(form, action, root=ROOT, sprites=None, *, verbose=True):
    name = f"E-{form}-{action}"
    sprites = sprites or root / "assets/sprites/enhanced"
    with Image.open(sprites / f"{name}.png") as source:
        image = source.copy()
    data = json.loads((root / "data/landmarks" / f"{name}.json").read_text(encoding="utf-8"))
    marks = data["landmarks"]
    check(image.size == (1024, 1024) and "A" in image.getbands(), name, "atlas format")
    check((data["cell"], data["frames"], len(marks)) == (256, 16, 16), name, "grid metadata")
    frames = []
    heights = []
    angles = []
    for i, mark in enumerate(marks):
        context = f"{name}[{i}]"
        x, y = i % 4 * 256, i // 4 * 256
        frame = image.crop((x, y, x + 256, y + 256))
        frames.append(frame)
        alpha = frame.getchannel("A")
        left, top, right, bottom = alpha.getbbox()
        check(min(left, top, 256 - right, 256 - bottom) >= 8, context, "alpha margin")
        check(mark["index"] == i, context, "frame order")
        for key in ("root", "head_top", "neck", "foot_anchor", "palm", "weapon_tip", "contact_foot"):
            point = mark[key]
            if point is None and key in ("weapon_tip", "contact_foot"):
                continue
            check(len(point) == 2 and all(isinstance(n, int) and 0 <= n < 256 for n in point)
                  and alpha.getpixel(tuple(point)) > 0, context, key)
        rx, ry = mark["root"]
        nx, ny = mark["neck"]
        check(abs(rx - 128) <= 3 and nx >= rx - 1 and ny < ry, context, "pelvis / neck / facing")
        angles.append(math.degrees(math.atan2(abs(nx - rx), ry - ny)))
        heights.append(ry)
        check(mark["head_top"][1] == top and mark["foot_anchor"][1] == bottom - 1,
              context, "silhouette landmarks")
        if mark["contact"] is None:
            check(mark["contact_foot"] is None and bottom - 1 < 236, context, "flight")
            if action == "run":
                check(231 <= bottom - 1 < 236, context, "low flight clearance")
        else:
            check(mark["contact"] in ("L", "R") and mark["contact_foot"] == mark["foot_anchor"]
                  and abs(bottom - 1 - 240) <= 1, context, "ground contact")
            height_tol = 0.035 if action == "run" else 0.04
            check(abs((240 - top) / FORMS[form] - 1) <= height_tol, context, "idle height")
        if action == "move-trans":
            expected = "start" if i < 4 else "brake" if i < 8 else None
            check(mark["phase"] in ((expected,) if expected else ("turn", "retreat", "settle")),
                  context, "transition phase")
    max_tilt = 18 if action == "run" else 20
    check(max(heights) - min(heights) <= 6 and max(angles) <= max_tilt, name, "torso motion")
    if action == "run":
        check(any(m["contact"] is None for m in marks) and
              {m["contact"] for m in marks} >= {"L", "R"}, name, "alternating steps and flight")
        overlap_box = (104, 165, 152, 222)
        mads = []
        for idx_a, idx_b in ((2, 10), (3, 11)):
            crop_a = frames[idx_a].crop(overlap_box).convert("RGB").tobytes()
            crop_b = frames[idx_b].crop(overlap_box).convert("RGB").tobytes()
            mads.append(sum(abs(a - b) for a, b in zip(crop_a, crop_b)) / len(crop_a))
        depth_mad = 0.5 * sum(mads)
        check(depth_mad >= 14.0 and min(mads) >= 14.0, name,
              f"true left/right depth occlusion MAD={depth_mad:.2f} (frames={mads[0]:.2f}, {mads[1]:.2f})")
        palm_offsets = [m["palm"][0] - m["root"][0] for m in marks]
        palm_span = max(palm_offsets) - min(palm_offsets)
        check(palm_span >= 12, name, f"arm counter-swing palm span {palm_span} px < 12")
    spans = []
    for side, group in groupby(marks, key=lambda m: m["contact"]):
        if side is not None:
            offsets = [m["contact_foot"][0] - m["root"][0] for m in group]
            spans.append(max(offsets) - min(offsets))
    check(spans and min(spans) >= 120, name, f"stance sweep {spans}")
    if verbose:
        print(f"{name}: stance={spans} px, pelvis={max(heights)-min(heights)} px, tilt={max(angles):.1f} deg")
    return frames


def main():
    destination = ROOT / "handoff/R1"
    destination.mkdir(parents=True, exist_ok=True)
    for form in FORMS:
        frames = validate(form, "run")
        validate(form, "move-trans")
        preview = []
        for frame in frames:
            canvas = Image.new("RGB", frame.size, "#88858a")
            canvas.paste(frame, mask=frame.getchannel("A"))
            preview.append(canvas)
        path = destination / f"{form}-run.gif"
        preview[0].save(path, save_all=True, append_images=preview[1:], duration=70, loop=0)
        with Image.open(path) as gif:
            check(gif.n_frames == 16 and gif.info["loop"] == 0, path, "GIF export")


if __name__ == "__main__":
    main()
