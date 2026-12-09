"""Extract Stage 12 body landmark candidates from segmented atlas pixels.

Requires Pillow, NumPy and SciPy. Output includes frame hashes and both silhouette
and anatomical measurements so weapon and horn excursions remain visible.
"""
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
ATLAS = ROOT / "assets/sprites/enhanced"
SIDE = 256
Y, X = np.indices((SIDE, SIDE))
CROSS = ndimage.generate_binary_structure(2, 2)

# Ground support is observed from the boot, then snapped to its final alpha row.
# None marks frames where the sprite is entirely off the ground.
RUN_SUPPORT = {
    "bnb": [182, 164, 106, 91, 59, None, None, None, 180, 178, 93, 71, 57, None, None, None],
    "bnb2": [186, 167, 132, 93, 74, None, None, None, 185, 162, 117, 104, 86, None, None, None],
}
# Occluded cheeks were located from the visible head/hand contours on the native frames.
OCCLUDED_FACE = {
    ("bnb", "hit", 10): (101, 206, 11, 9),
    ("bnb", "hit", 11): (185, 217, 11, 8),
    ("bnb", "link56", 6): (153, 91, 10, 9),
    ("bnb2", "hit", 11): (175, 208, 10, 8),
}
TRANS_SUPPORT = {
    "bnb": [176, 166, 148, 69, 47, 108, 136, 196, 184, 159, 140, 110, 162, 168, 174, 98],
    "bnb2": [137, 132, 127, 77, 79, 64, 141, 186, 143, 111, 127, 103, 99, 159, 158, 101],
}


def frames(image):
    for index in range(16):
        x, y = index % 4 * SIDE, index // 4 * SIDE
        yield image.crop((x, y, x + SIDE, y + SIDE))


def nearest(mask, x, y):
    ys, xs = np.nonzero(mask)
    if not len(xs):
        raise ValueError("Empty landmark mask")
    index = np.argmin((xs - x) ** 2 + (ys - y) ** 2)
    return [int(xs[index]), int(ys[index])]


def bounds(mask):
    ys, xs = np.nonzero(mask)
    return [int(xs.min()), int(ys.min()), int(xs.max() + 1), int(ys.max() + 1)]


def face_component(skin, top, locomotion):
    labels, count = ndimage.label(skin, structure=CROSS)
    components = ndimage.find_objects(labels)
    scored = []
    for idx in range(count):
        sy, sx = components[idx]
        w, h = sx.stop - sx.start, sy.stop - sy.start
        if w < 5 or h < 5 or sy.start > min(top + (70 if locomotion else 130), 194):
            continue
        local = labels[sy, sx] == idx + 1
        # Broad, compact cheek clusters take precedence over low hands and exposed knees.
        strength = local.sum() * (0.55 + min(w, h) / max(w, h)) - (sy.start - top) * 1.7
        scored.append((strength, idx + 1))
    if not scored:
        return None
    return labels == max(scored)[1]


def measure(frame, action, form, index):
    r, g, b, alpha = np.asarray(frame, dtype=np.int16).transpose((2, 0, 1))
    solid = alpha > 32
    bbox = bounds(solid)
    top, bottom = bbox[1], bbox[3] - 1
    locomotion = action in ("run", "move-trans")
    skin = solid & (r >= g + 9) & (g >= b + 7) & (r >= 120) & (g >= 72)
    if form == "bnb2":
        horn = solid & (r > 86) & (r > g + 33) & (r > b + 27) & (Y < top + 120)
        if horn.any():
            horn_y = bounds(horn)[1]
            horn_x = int(np.median(X[horn & (Y < horn_y + 28)]))
            cheek = skin & (np.abs(X - horn_x) <= 25) & (Y >= horn_y + 22) & (Y <= horn_y + 58)
            face = face_component(cheek, horn_y + 22, locomotion)
        else:
            face = face_component(skin, top, locomotion)
    else:
        face = face_component(skin, top, locomotion)
    if face is None and (form, action, index) not in OCCLUDED_FACE:
        face = face_component(skin, top, locomotion)
    if face is None:
        x, y, w, h = OCCLUDED_FACE[(form, action, index)]
        face = solid & (X >= x) & (X < x + w) & (Y >= y) & (Y < y + h)
    fx0, fy0, fx1, fy1 = bounds(face)
    fx = (fx0 + fx1) // 2
    fy = (fy0 + fy1) // 2

    # Crown cap is connected pale hair immediately above the cheek. Red horn and cyan
    # blade pigment are excluded by chroma before bounding the candidate.
    hair = solid & (r >= 64) & (g >= 62) & (np.abs(r - g) <= 18) & (np.abs(b - r) <= 25)
    cap_depth = 30 if form == "bnb2" else 43
    cap = hair & (X >= fx - 16) & (X <= fx + 13) & (Y >= fy - cap_depth) & (Y < fy)
    skull_top = bounds(cap)[1] if cap.any() else fy0
    head = nearest(cap if cap.any() else face, fx, skull_top)
    neck = nearest(solid, fx - 10, fy1 + 7)
    pelvis = nearest(solid, fx - (34 if locomotion else 24), fy1 + (42 if locomotion else 50))

    # Dark leather excludes bright ice even if the attack stamp reaches the floor.
    leather = solid & (r < 85) & (g < 85) & (b < 89)
    lower = leather & (Y >= max(fy1 + 15, bottom - 31))
    foot_mask = lower if lower.any() else solid & (Y == bottom)
    bottom_boot = bounds(foot_mask)[3] - 1
    source = (RUN_SUPPORT if action == "run" else TRANS_SUPPORT)[form][index] if locomotion else 128
    target_x = source if source is not None else 128
    foot = nearest(foot_mask & (Y == bottom_boot), target_x, bottom_boot)

    if locomotion and action == "run":
        contact = ("R" if index < 8 else "L") if source is not None else None
        phase = ("contact", "down", "support", "passing", "push", "flight", "flight", "flight")[index % 8]
    elif locomotion:
        contact = "R" if index < 6 or index >= 12 else "L"
        phase = "start" if index < 6 else "brake" if index < 12 else "turn"
    else:
        contact = None
        phase = action

    weapon = solid & (b >= 104) & (b >= r + 32) & (g >= r + 24) & (Y >= fy)
    hands = skin & ~ndimage.binary_dilation(face, iterations=6) & (Y >= fy - 8) & (Y <= pelvis[1] + 20)
    if form == "bnb":
        gloves = solid & (b > r + 11) & (b < 180) & (g < 156) & (Y >= fy + 9) & (Y <= fy + 65)
        palm = nearest(gloves if gloves.any() else solid, fx + (24 if locomotion else 15), fy + 28)
    else:
        palm = nearest(hands if hands.any() else solid, fx + (18 if locomotion else 20), fy + 23)
    blade_tip = None
    if weapon.any():
        ys, xs = np.nonzero(weapon)
        farthest = np.argmax((xs - palm[0]) ** 2 + (ys - palm[1]) ** 2)
        blade_tip = [int(xs[farthest]), int(ys[farthest])]

    # Keep the crown and silhouette summit separate for the sprint regression gate.
    silhouette_top = nearest(solid & (Y == top), fx, top)
    return {
        "index": index, "phase": phase, "root": [128, 240], "bbox": bbox,
        "head_top": silhouette_top if locomotion else head,
        "head": head, "skull": [fx0 - 5, skull_top, fx1 + 2, fy1],
        "neck": neck, "torso": pelvis, "pelvis": pelvis,
        "foot_anchor": foot, "foot": foot, "contact_foot": foot if contact else None,
        "contact": contact, "palm": palm, "hand": palm, "weapon_tip": blade_tip,
        "sha256": hashlib.sha256(frame.tobytes()).hexdigest(),
    }


def main():
    review_path = ROOT / "tools/stage5d-head-review.json"
    review = json.loads(review_path.read_text(encoding="utf-8"))
    for path in sorted(ATLAS.glob("E-bnb*.png")):
        _, form, action = path.stem.split("-", 2)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        output = ROOT / "data/landmarks" / (path.stem + ".json")
        if action in ("run", "move-trans"):
            calibrated = json.loads(output.read_text(encoding="utf-8"))
            if calibrated["sha256"] != digest:
                raise ValueError(f"Recalibrate sprint atlas before updating metadata: {path}")
            marks = calibrated["landmarks"]
        else:
            with Image.open(path) as source:
                marks = [measure(frame, action, form, i) for i, frame in enumerate(frames(source.convert("RGBA")))]
            output.write_text(json.dumps({"cell": SIDE, "frames": 16, "sha256": digest, "landmarks": marks},
                                         ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
        review["sheets"][path.stem] = {"sha256": digest, "frames": [{"skull": m["skull"]} for m in marks]}
    review_path.write_text(json.dumps(review, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
