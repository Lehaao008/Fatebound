"""Validate imported Stage 12 character art and its pixel landmarks."""
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "assets/sprites/enhanced"
LANDMARKS = ROOT / "data/landmarks"
FORMS = ("bnb", "bnb2")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def cells(image, size, count):
    if image.size != (size * 4, size * (count // 4)):
        raise ValueError(f"Unexpected {count}-cell atlas dimensions: {image.size}")
    for i in range(count):
        x, y = i % 4 * size, i // 4 * size
        yield image.crop((x, y, x + size, y + size))


def audit_body(path):
    record = json.loads((LANDMARKS / (path.stem + ".json")).read_text(encoding="utf-8"))
    if (record["cell"], record["frames"], record["sha256"]) != (256, 16, digest(path)):
        raise ValueError(f"{path.name}: atlas and landmark hashes or layout disagree")
    points = record["landmarks"]
    if len(points) != 16:
        raise ValueError(f"{path.name}: expected 16 landmarks")
    hashes = []
    with Image.open(path) as img:
        for index, (frame, mark) in enumerate(zip(cells(img.convert("RGBA"), 256, 16), points, strict=True)):
            digest_cell = hashlib.sha256(frame.tobytes()).hexdigest()
            if mark["index"] != index or mark["sha256"] != digest_cell or mark["bbox"] != list(frame.getbbox()):
                raise ValueError(f"{path.name}/{index}: stale landmarks")
            rgb = np.asarray(frame)
            alpha = rgb[:, :, 3]
            if np.any((alpha > 0) & (alpha < 25)) or len(np.unique(rgb[alpha > 0], axis=0)) > 112:
                raise ValueError(f"{path.name}/{index}: palette or low alpha regression")
            for field in ("head", "neck", "torso", "foot", "hand", "weapon_tip"):
                point = mark[field]
                if point is None and field == "weapon_tip":
                    continue
                if not (isinstance(point, list) and len(point) == 2 and all(0 <= v < 256 for v in point)
                        and alpha[point[1], point[0]] > 0):
                    raise ValueError(f"{path.name}/{index}: invalid visible {field}")
            hashes.append(digest_cell)
    return hashes


def main():
    atlases = {
        form: {path.stem.removeprefix(f"E-{form}-"): audit_body(path) for path in sorted(SPRITES.glob(f"E-{form}-*.png"))}
        for form in FORMS
    }
    count = sum(len(body) for body in atlases.values())
    equivalent = atlases["bnb"].keys() & atlases["bnb2"].keys()
    pairs = [(a, b) for action in equivalent for a, b in zip(atlases["bnb"][action], atlases["bnb2"][action], strict=True)]
    if count != 41 or len(pairs) != 320 or any(a == b for a, b in pairs):
        raise ValueError("Expected 41 measured sheets and 320 distinct cross-form frames")

    files = [*SPRITES.glob("E-vfx-bnb*.png"), SPRITES / "E-vfx-lg2-dragon-pillar.png"]
    if len(files) != 18:
        raise ValueError("Expected all 18 VFX sheets")
    for path in files:
        with Image.open(path) as img:
            for cell in cells(img.convert("RGBA"), 512, 12):
                alpha = np.asarray(cell)[:, :, 3]
                if not alpha.any() or np.any((alpha > 0) & (alpha < 25)):
                    raise ValueError(f"{path.name}: empty cell or soft alpha edge")
    counts = sum(1 for p in (ROOT / "art/pixel/bnb").glob("*.png")) + sum(1 for p in SPRITES.glob("E-cutin-bnb*.png"))
    if counts != 11:
        raise ValueError("Expected 11 UI assets")
    print(f"STAGE12_ART_PASS {count} body sheets, {count * 16} landmarks, {len(pairs)} distinct pairs,"
          f" {len(files)} VFX sheets, {counts} UI images")


if __name__ == "__main__":
    main()
