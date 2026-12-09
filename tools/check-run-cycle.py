"""Validate Stage 7 S1 compact BVN sprint atlases and export their run cycles. Requires Pillow."""
import argparse
import json
import math
import statistics
from itertools import groupby
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
FORMS = {"fy": 176, "fy2": 176, "lg": 181, "lg2": 181, "lg3": 181, "bnb": 178, "bnb2": 182}

SPAN_MIN_PX = 54.0
SPAN_MAX_PX = 92.0
LEAN_MIN_DEG = 14.0
LEAN_MAX_DEG = 28.0
HEIGHT_MIN_PX = 150
HEIGHT_MAX_PX = 168
MIN_CYCLE_BOB_PX = 6.0
MAX_GROUND_PELVIS_BOB_PX = 6.0
MIN_LOWER_GARMENT_MEDIAN_W = 36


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
    frame_heights = []
    tops = []
    bottoms = []
    ground_pelvis_ys = []
    angles = []
    lower_widths = []

    for i, mark in enumerate(marks):
        context = f"{name}[{i}]"
        x, y = i % 4 * 256, i // 4 * 256
        frame = image.crop((x, y, x + 256, y + 256))
        frames.append(frame)
        alpha = frame.getchannel("A")
        solid_mask = alpha.point(lambda a: 255 if a > 32 else 0)
        bbox = solid_mask.getbbox()
        check(bbox is not None, context, "empty frame")
        left, top, right, bottom = bbox
        check(min(left, top, 256 - right, 256 - bottom) >= 8, context, "alpha margin")
        check(mark["index"] == i, context, "frame order")

        root_pt = mark.get("root")
        check(
            isinstance(root_pt, list)
            and len(root_pt) == 2
            and all(isinstance(n, (int, float)) for n in root_pt)
            and abs(float(root_pt[0]) - 128.0) <= 3.0
            and abs(float(root_pt[1]) - 240.0) <= 1.0,
            context,
            f"root must be [128.0, 240.0], got {root_pt}",
        )

        body_keys = ("head_top", "neck", "foot_anchor", "palm", "weapon_tip", "contact_foot")
        if "pelvis" in mark:
            body_keys = ("pelvis", *body_keys)
        for key in body_keys:
            point = mark.get(key)
            if point is None and key in ("weapon_tip", "contact_foot"):
                continue
            check(
                isinstance(point, list)
                and len(point) == 2
                and all(isinstance(n, (int, float)) and 0 <= round(n) < 256 for n in point)
                and alpha.getpixel((round(point[0]), round(point[1]))) > 0,
                context,
                key,
            )

        px, py = mark.get("pelvis", [128, top + round((bottom - top) * 0.47)])
        nx, ny = mark["neck"]
        check(abs(px - 128) <= 8 and nx >= px - 1 and ny < py, context, "pelvis / neck / facing")
        angles.append(math.degrees(math.atan2(abs(nx - px), py - ny)))

        h_px = bottom - top
        check(HEIGHT_MIN_PX <= h_px <= HEIGHT_MAX_PX, context, f"sprint height {h_px} not in [{HEIGHT_MIN_PX}, {HEIGHT_MAX_PX}]")
        frame_heights.append(h_px)
        tops.append(top)
        bottoms.append(bottom - 1)

        check(
            round(mark["head_top"][1]) == top and round(mark["foot_anchor"][1]) == bottom - 1,
            context,
            "silhouette landmarks",
        )

        # Anti-stick-leg lower-body width gate: y in [foot_y - 56, foot_y - 18], alpha > 32
        foot_y = bottom - 1
        y_lo = max(0, foot_y - 56)
        y_hi = max(y_lo + 1, foot_y - 18)
        lower_bbox = solid_mask.crop((0, y_lo, 256, y_hi)).getbbox()
        lower_w = (lower_bbox[2] - lower_bbox[0]) if lower_bbox is not None else 0
        lower_widths.append(lower_w)

        if mark["contact"] is None:
            check(mark["contact_foot"] is None and bottom - 1 < 236, context, "flight")
            if action == "run":
                check(231 <= bottom - 1 < 236, context, "low flight clearance")
        else:
            check(
                mark["contact"] in ("L", "R")
                and mark["contact_foot"] == mark["foot_anchor"]
                and abs(bottom - 1 - 240) <= 1,
                context,
                "ground contact",
            )
            ground_pelvis_ys.append(float(py))

        if action == "move-trans":
            if i < 6:
                check(mark["phase"] == "start", context, "transition start phase (0..5)")
            elif i < 12:
                check(mark["phase"] == "brake", context, "transition brake phase (6..11)")
            else:
                check(mark["phase"] in ("turn", "retreat", "settle"), context, "transition turn phase (12..15)")

    median_lower_w = statistics.median(lower_widths)
    check(
        median_lower_w >= MIN_LOWER_GARMENT_MEDIAN_W,
        name,
        f"stick-leg rejected: median lower-body width {median_lower_w:.1f} px < {MIN_LOWER_GARMENT_MEDIAN_W} px",
    )

    max_lean = max(angles)
    check(
        LEAN_MIN_DEG <= max_lean <= LEAN_MAX_DEG,
        name,
        f"torso forward lean {max_lean:.1f} deg not in [{LEAN_MIN_DEG}, {LEAN_MAX_DEG}]",
    )

    ground_pelvis_bob = (max(ground_pelvis_ys) - min(ground_pelvis_ys)) if ground_pelvis_ys else 0.0
    cycle_bob = max(
        max(tops) - min(tops),
        max(frame_heights) - min(frame_heights),
        max(bottoms) - min(bottoms),
    )
    check(
        ground_pelvis_bob <= MAX_GROUND_PELVIS_BOB_PX,
        name,
        f"ground pelvis bob {ground_pelvis_bob:.1f} px > {MAX_GROUND_PELVIS_BOB_PX} px",
    )
    check(
        cycle_bob >= MIN_CYCLE_BOB_PX,
        name,
        f"full-cycle vertical dynamic range {cycle_bob:.1f} px < {MIN_CYCLE_BOB_PX} px",
    )

    if action == "run":
        check(
            any(m["contact"] is None for m in marks) and {m["contact"] for m in marks} >= {"L", "R"},
            name,
            "alternating steps and flight",
        )
        overlap_box = (104, 165, 152, 222)
        mads = []
        for idx_a, idx_b in ((2, 10), (3, 11)):
            crop_a = frames[idx_a].crop(overlap_box).convert("RGB").tobytes()
            crop_b = frames[idx_b].crop(overlap_box).convert("RGB").tobytes()
            mads.append(sum(abs(a - b) for a, b in zip(crop_a, crop_b)) / len(crop_a))
        depth_mad = 0.5 * sum(mads)
        check(
            depth_mad >= 14.0 and min(mads) >= 14.0,
            name,
            f"true left/right depth occlusion MAD={depth_mad:.2f} (frames={mads[0]:.2f}, {mads[1]:.2f})",
        )
        palm_offsets = [m["palm"][0] - m["root"][0] for m in marks]
        palm_span = max(palm_offsets) - min(palm_offsets)
        check(palm_span >= 12, name, f"arm counter-swing palm span {palm_span} px < 12")

    spans = []
    for side, group in groupby(marks, key=lambda m: m["contact"]):
        if side is not None:
            offsets = [m["contact_foot"][0] - m["root"][0] for m in group]
            spans.append(round(max(offsets) - min(offsets), 2))
    check(
        spans and min(spans) >= SPAN_MIN_PX and max(spans) <= SPAN_MAX_PX,
        name,
        f"compact BVN stance sweep {spans} outside [{SPAN_MIN_PX}, {SPAN_MAX_PX}]",
    )

    if verbose:
        print(
            f"PASS {name}: stance={spans} px, height={min(frame_heights)}..{max(frame_heights)} px, "
            f"bob={cycle_bob} px (ground_pelvis={ground_pelvis_bob:.1f} px), "
            f"lean={max_lean:.1f} deg, lower_w_med={median_lower_w:.1f} px"
        )
    return frames


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview-dir", type=Path, default=ROOT / "handoff/S1")
    destination = parser.parse_args().preview_dir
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
        preview[0].save(path, save_all=True, append_images=preview[1:], duration=65, loop=0)
        with Image.open(path) as gif:
            check(gif.n_frames == 16 and gif.info["loop"] == 0, path, "GIF export")
    print(f"ALL {2 * len(FORMS)} RUN & MOVE-TRANS ATLASES PASSED STAGE 7 COMPACT BVN GATES.")


if __name__ == "__main__":
    main()
