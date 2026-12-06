"""Resample 256px body atlases to the profile's standing reference in fighter-scale.json."""

import argparse
import json
from pathlib import Path

from PIL import Image


CELL = 256
ROOT = Path(__file__).resolve().parents[1]
SPRITES = Path("assets/sprites/enhanced")
LANDMARKS = Path("data/landmarks")


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def body_sheets(root):
    config = root / "data/config"
    assets = read_json(config / "stage4b-assets.json")
    legacy = [dict(item, cell=CELL, landmarks=str(LANDMARKS / (item["id"] + ".json")))
              for item in assets if item["kind"] == "body_16" and item["cell"] == [CELL, CELL]]
    current = [item for item in read_json(config / "stage5c-atlases.json")["sheets"]
               if item["kind"] == "body" and item["cell"] == CELL]
    sheets = {item["id"]: item for item in legacy + current}
    return [item for atlas, item in sheets.items()
            if not atlas.endswith(("-run", "-move-trans")) and (root / SPRITES / item["file"]).is_file()]


def project_point(point, origin, factor, offset=(0, 0)):
    return [round(pivot + (coordinate - pivot) * factor + shift, 6)
            for coordinate, pivot, shift in zip(point, origin, offset)]


def raster_frame(frame, origin, factor, can_shift):
    if abs(factor - 1.0) < 1e-8:
        return frame, (0, 0), False
    bounds = frame.getchannel("A").getbbox()
    offset = (0, 0)
    cropped = False
    if bounds:
        first = project_point(bounds[:2], origin, factor)
        last = project_point(bounds[2:], origin, factor)
        if can_shift:
            # Moving both the pixels and anchors keeps the same world position.
            offset = tuple(max(-low, min(0.0, CELL - high)) if high - low <= CELL else 0.0
                           for low, high in zip(first, last))
        cropped = any(low + shift < -0.5 or high + shift > CELL + 0.5
                      for low, high, shift in zip(first, last, offset))
    inv = 1.0 / factor
    x, y = origin
    result = frame.transform(
        (CELL, CELL), Image.Transform.AFFINE,
        (inv, 0, x * (1 - inv) - offset[0] * inv, 0, inv, y * (1 - inv) - offset[1] * inv),
        resample=Image.Resampling.NEAREST,
    )
    return result, offset, cropped


def normalize(sheet, root, output, target):
    atlas_path = SPRITES / sheet["file"]
    marks_path = Path(sheet["landmarks"])
    with Image.open(root / atlas_path) as source:
        atlas = source.convert("RGBA")
    cols, rows = sheet["columns"], sheet["rows"]
    if atlas.size != (cols * CELL, rows * CELL):
        raise ValueError(f"{atlas_path}: {atlas.size} does not match {cols}×{rows} of {CELL}px")

    record = read_json(root / marks_path) if (root / marks_path).is_file() else None
    frames = record["landmarks"] if record is not None else None
    if frames is not None and len(frames) != cols * rows:
        raise ValueError(f"{marks_path}: expected {cols * rows} annotated frames")
    if frames is None:
        if not sheet["id"].endswith("-body"):
            raise ValueError(f"{marks_path}: per-frame landmarks required")
        # Guard/super sheets start with a clean standing cel. Use one scale for
        # the full sheet so raised weapons and crouching poses retain their proportions.
        idle = atlas.crop((0, 0, CELL, CELL)).getchannel("A").getbbox()
        if idle is None:
            raise ValueError(f"{atlas_path}: empty reference cel")
        reference = idle[3] - idle[1]

    transformed = Image.new("RGBA", atlas.size)
    heights = []
    clipped = 0
    fitted = 0
    for index in range(cols * rows):
        x, y = index % cols * CELL, index // cols * CELL
        frame = atlas.crop((x, y, x + CELL, y + CELL))
        if frames is None:
            origin, height = [128, 216], reference
        else:
            marks = frames[index]
            origin = marks["foot_anchor"]
            height = origin[1] - marks["head_top"][1]
        if height <= 0:
            raise ValueError(f"{atlas_path}[{index}]: invalid standing height {height}")
        factor = target / height
        if frames is not None:
            left, top, right, bottom = frame.getchannel("A").getbbox()
            fit = (CELL - 4) / max(right - left, bottom - top)
            if factor > fit:
                # Keep the entire silhouette. The renderer restores the remaining scale.
                factor = fit
                fitted += 1
        result, offset, cropped = raster_frame(frame, origin, factor, frames is not None)
        clipped += int(cropped)
        transformed.paste(result, (x, y))
        heights.append(height)
        if frames is not None and abs(factor - 1.0) >= 1e-8:
            for name, value in marks.items():
                if isinstance(value, list) and len(value) == 2 and all(type(n) in (float, int) for n in value):
                    marks[name] = project_point(value, origin, factor, offset)

    if output is not None:
        for relative in (atlas_path, marks_path) if record is not None else (atlas_path,):
            (output / relative).parent.mkdir(parents=True, exist_ok=True)
        transformed.save(output / atlas_path, optimize=True)
        if record is not None:
            (output / marks_path).write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n",
                                             encoding="utf-8", newline="\n")
    source = "per-frame landmarks" if frames is not None else "standing cel alpha, uniform sheet scale"
    print(f"{sheet['id']}: {min(heights):g}..{max(heights):g} -> {target:g} px "
          f"({source}; {fitted} fit to cell, {clipped}/{cols * rows} cels clipped)")
    return clipped


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="source project")
    parser.add_argument("--atlas", nargs="+", metavar="ID", help="limit processing to these atlas IDs")
    destination = parser.add_mutually_exclusive_group()
    destination.add_argument("--output-root", type=Path, help="write an overlay for a separate project tree")
    destination.add_argument("--write", action="store_true", help="normalize the source project in place")
    args = parser.parse_args()
    root = args.root.resolve()
    output = root if args.write else args.output_root
    if args.output_root is not None and args.output_root.resolve() == root:
        parser.error("use --write to normalize the source project in place")
    try:
        scales = read_json(root / "data/config/fighter-scale.json")["profiles"]
        sheets = body_sheets(root)
        if args.atlas:
            selected = set(args.atlas)
            missing = selected - {item["id"] for item in sheets}
            if missing:
                raise ValueError(f"missing body atlases: {', '.join(sorted(missing))}")
            sheets = [item for item in sheets if item["id"] in selected]
        clipped = sum(normalize(sheet, root, output, scales[sheet["profile"]]["idle_reference"]["ref_px_height"])
                      for sheet in sheets)
        print(f"{len(sheets)} atlases processed; {clipped} cels intersect a cell boundary after scaling")
    except (OSError, TypeError, KeyError, ValueError) as error:
        parser.exit(1, f"Body scale normalization failed: {error}\n")


if __name__ == "__main__":
    main()
