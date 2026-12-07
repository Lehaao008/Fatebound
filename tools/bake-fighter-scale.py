"""Bake profile scales from idle frame 0 and report atlas height deviations."""

import argparse
import json
from itertools import groupby
from pathlib import Path
from statistics import mean, median

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / "data/config"
STAGE4B_ART = ROOT / "art/pixel/stage4b"
SPRITES = ROOT / "assets/sprites"
CANONICAL_CELL = 256
DEVIATION_LIMIT = 0.04
FIXED_RUN_STRIDE_WORLD = 384.0
LEGACY_RENDER_REFERENCES = {
    "fy": {
        "fy-combat": ("stage1-fy-combat", 112),
        "stage3b/fy-directionals": ("stage3b/fy-directionals", 112),
    },
    "fy2": {
        "stage3c/C-fy2-s1": ("stage3c/C-fy2-s1", 128),
        "stage3c/C-fy2-s2": ("stage3c/C-fy2-s2", 128),
    },
    "lg": {
        "lg-combat": ("stage1-lg-combat", 112),
        "stage3b/lg-directionals": ("stage3b/lg-directionals", 112),
        "stage4b/E-lg-guard-body": ("stage4b/E-lg-guard-body", 128),
    },
    "lg2": {
        "stage3c/C-lg2-s1": ("stage3c/C-lg2-s1", 128),
        "stage3c/C-lg2-s2": ("stage3c/C-lg2-s2", 128),
        "stage3c/C-lg2-states": ("stage3c/C-lg2-states", 128),
    },
    "lg3": {
        "stage3c/C-lg3-s1": ("stage3c/C-lg3-s1", 128),
        "stage3c/C-lg3-s2": ("stage3c/C-lg3-s2", 128),
        "stage3c/C-lg3-states": ("stage3c/C-lg3-states", 128),
    },
}


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def run_stride(profile, px_to_world):
    _ = px_to_world
    atlas = read_json(ROOT / "data/landmarks" / f"E-{profile}-run.json")
    planted_groups = 0
    for foot, frames in groupby(atlas["landmarks"], key=lambda frame: frame["contact"]):
        if foot is None:
            continue
        offsets = [frame["contact_foot"][0] - frame["root"][0] for frame in frames]
        if len(offsets) >= 2 and max(offsets) - min(offsets) > 0:
            planted_groups += 1
    if planted_groups < 2:
        raise ValueError(f"{profile}: expected alternating planted foot groups in E-{profile}-run.json")
    # Stage 7 decouples fixed 16x2-tick (32t * 12 wpx/t = 384 wpx) crisp run cadence from pixel foot span.
    return FIXED_RUN_STRIDE_WORLD


def alpha_bounds(path, columns, rows, width, height):
    with Image.open(path) as image:
        if image.size != (columns * width, rows * height):
            raise ValueError(f"{path.name}: unexpected atlas dimensions {image.size}")
        alpha = image.convert("RGBA").getchannel("A")
    bounds = []
    for row in range(rows):
        for column in range(columns):
            x, y = column * width, row * height
            bounds.append(alpha.crop((x, y, x + width, y + height)).getbbox())
    return bounds


def body_height(foot, head, label):
    height = foot[1] - head[1]
    if height <= 0:
        raise ValueError(f"{label}: foot anchor must be below head top")
    return height


def bake_legacy_render_references(profile_id, profile):
    references = {}
    for atlas, (source, height) in LEGACY_RENDER_REFERENCES[profile_id].items():
        path = ROOT / "art/pixel" / f"{source}.png"
        width = 128
        if atlas.startswith("stage4b/") and not path.is_file():
            path = SPRITES / "enhanced" / path.name
            width = height = CANONICAL_CELL
        with Image.open(path) as image:
            alpha = image.convert("RGBA").crop((0, 0, width, height)).getchannel("A")
            bounds = alpha.point(lambda value: 255 if value > 32 else 0).getbbox()
        if bounds is None:
            raise ValueError(f"{path.name}: neutral tile is empty")
        references[atlas] = bounds[3] - bounds[1]
    changed = profile.get("legacy_render_reference_px") != references
    profile["legacy_render_reference_px"] = references
    return changed


def bake_reference(profile_id, profile, idle_id, items, installed, marks, default_cell):
    item = items[idle_id]
    record = installed[idle_id]
    columns = record.get("columns", item["columns"])
    rows = record.get("rows", item["rows"])
    width, height = record.get("runtime_cell", default_cell)
    path = STAGE4B_ART / item["file"]
    bounds = alpha_bounds(path, columns, rows, width, height)[0]
    if bounds is None:
        raise ValueError(f"{idle_id}: idle frame 0 is empty")

    frame = marks[idle_id][0]
    foot = frame["foot"]
    head = frame.get("head_top", frame.get("crown"))
    source = "head_top" if "head_top" in frame else "crown"
    if head is None:
        # The two FY idle sheets have no annotated head top.
        units = CANONICAL_CELL / height
        head = [(bounds[0] + bounds[2]) * 0.5 * units, bounds[1] * units]
        source = "idle alpha top"
    reference_height = body_height(foot, head, idle_id)
    reference = {
        "atlas": f"stage4b/{idle_id}",
        "frame": 0,
        "cell_height": CANONICAL_CELL,
        "foot_anchor": foot,
        "head_top": head,
        "head_top_source": source,
        "ref_px_height": reference_height,
    }
    print(f"| {profile_id} | {idle_id} | {source} | {reference_height:g} | "
          f"{profile['world_standing_height'] / reference_height:.9f} |")
    return reference


def report_atlas(profile, atlas, heights, reference, method):
    if not heights:
        raise ValueError(f"{atlas}: no measurable body frames")
    middle = median(heights)
    deviation = (middle - reference) / reference
    result = "REPORT" if abs(deviation) > DEVIATION_LIMIT else "OK"
    print(f"| {profile} | {atlas} | {method} | {len(heights)} | {middle:.2f} | "
          f"{reference:g} | {deviation:+.2%} | {result} |")


def report_atlases(references, enhanced, items, installed):
    print("\n| Profile | Atlas | Height source | Frames | Median px | Idle ref px | Deviation | > 4% |")
    print("| --- | --- | --- | ---: | ---: | ---: | ---: | --- |")
    for item in enhanced:
        if item["kind"] != "body" or item["cell"] != CANONICAL_CELL:
            continue
        atlas = item["id"]
        profile = item["profile"]
        count = item["columns"] * item["rows"]
        expected_size = (item["columns"] * CANONICAL_CELL, item["rows"] * CANONICAL_CELL)
        path = SPRITES / "enhanced" / item["file"]
        if not path.is_file() and item.get("prefer_strike"):
            print(f"| {profile} | enhanced/{atlas} | pending art | 0 | — | "
                  f"{references[profile]:g} | — | — |")
            continue
        with Image.open(path) as image:
            if image.size != expected_size:
                raise ValueError(f"{atlas}: expected size {expected_size}, got {image.size}")
        marks = read_json(ROOT / item["landmarks"])["landmarks"]
        if len(marks) != count:
            raise ValueError(f"{atlas}: expected {count} landmark frames, got {len(marks)}")
        heights = [body_height(frame["foot_anchor"], frame["head_top"], f"{atlas}[{index}]")
                   for index, frame in enumerate(marks)]
        report_atlas(profile, f"enhanced/{atlas}", heights, references[profile], "body landmarks")

    for item in items.values():
        atlas = item["id"]
        if item["kind"] != "body_16" or atlas in installed:
            continue
        folder = "stage5b" if atlas.endswith(("-run", "-move-trans")) else "enhanced"
        path = SPRITES / folder / item["file"]
        if not path.is_file() or item["cell"][1] != CANONICAL_CELL:
            continue
        bounds = alpha_bounds(path, item["columns"], item["rows"], *item["cell"])
        heights = [box[3] - box[1] for box in bounds if box is not None]
        profile = item["profile"]
        report_atlas(profile, f"{folder}/{atlas}", heights, references[profile], "alpha bounds")


def bake(write, dry_run=False, out_path=None):
    path = CONFIG / "fighter-scale.json"
    config = read_json(path)
    animation = read_json(CONFIG / "stage4b-animation.json")
    items = {item["id"]: item for item in read_json(CONFIG / "stage4b-assets.json")}
    installed = read_json(STAGE4B_ART / "manifest.json")["assets"]
    marks = read_json(STAGE4B_ART / "landmarks.json")
    enhanced = read_json(CONFIG / "stage5c-atlases.json")["sheets"]
    print("# Fighter scale bake")
    print("\n| Profile | Idle frame 0 | Head source | Reference px (256 cell) | px_to_world |")
    print("| --- | --- | --- | ---: | ---: |")
    references = {}
    stale = []
    for profile_id, profile in config["profiles"].items():
        idle_id = animation["profiles"][profile_id]["idle"]["id"]
        reference = bake_reference(profile_id, profile, idle_id, items, installed, marks,
                                   animation["runtime_cell"])
        height = reference["ref_px_height"]
        references[profile_id] = height
        coefficient = profile["world_standing_height"] / height
        stride = run_stride(profile_id, coefficient)
        legacy_changed = bake_legacy_render_references(profile_id, profile)
        if (profile.get("idle_reference") != reference or profile.get("px_to_world") != coefficient
                or profile.get("run_stride_world") != stride or legacy_changed):
            stale.append(profile_id)
        profile["idle_reference"] = reference
        profile["px_to_world"] = coefficient
        profile["run_stride_world"] = stride
    report_atlases(references, enhanced, items, installed)

    if out_path is not None:
        config["revision"] = max(config["revision"], 4)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(config, indent=2, ensure_ascii=False) + "\n",
                            encoding="utf-8", newline="\n")
    if dry_run:
        return
    if write:
        config["revision"] = max(config["revision"], 4)
        temporary = path.with_suffix(".tmp")
        temporary.write_text(json.dumps(config, indent=2, ensure_ascii=False) + "\n",
                             encoding="utf-8", newline="\n")
        temporary.replace(path)
    elif stale:
        raise ValueError(f"baked values are out of date for {', '.join(stale)} (run with --write)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true",
                        help="update idle references, px_to_world and run_stride_world in fighter-scale.json")
    parser.add_argument("--dry-run", action="store_true",
                        help="report baked values and deviations without modifying fighter-scale.json")
    parser.add_argument("--out", type=Path, default=None,
                        help="optional output path for previewing baked fighter-scale JSON (e.g. handoff/S1/)")
    args = parser.parse_args()
    try:
        bake(args.write, dry_run=args.dry_run, out_path=args.out)
    except (OSError, ValueError, KeyError) as error:
        parser.exit(1, f"Scale bake failed: {error}\n")


if __name__ == "__main__":
    main()
