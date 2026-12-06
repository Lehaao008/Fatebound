"""Register one world scale per character atlas from its standing silhouette."""
import argparse
import json
import re
from pathlib import Path

from PIL import Image


PROJECT = Path(__file__).resolve().parents[1]
HEIGHTS = {"fy": 120.0, "fy2": 120.0, "lg": 122.0, "lg2": 122.0, "lg3": 122.0}
NORMAL_ZOOM = 0.94
MIN_SCREEN_RATIO = 0.185
MAX_SCREEN_RATIO = 0.195


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def height_with_hair_horns(path, cell_size, index):
    with Image.open(path) as image:
        width, height = cell_size
        columns = image.width // width
        x, y = index % columns * width, index // columns * height
        alpha = image.convert("RGBA").crop((x, y, x + width, y + height)).getchannel("A")
        bounds = alpha.point(lambda value: 255 if value >= 128 else 0).getbbox()
    if not bounds or bounds[3] - bounds[1] < 32:
        raise ValueError(f"{path.name} cell {index} has no standing silhouette")
    return bounds[3] - bounds[1]


def calibration_record(height, world_height, reference, cell, runtime_hash=""):
    return {
        "height_with_hair_horns": height,
        "atlas_scale": round(world_height / height, 9),
        "reference": reference,
        "reference_cell": cell,
        **({"runtime_sha256": runtime_hash} if runtime_hash else {}),
    }


def calibrate(project, raw_dir=None):
    config = project / "data" / "config"
    art = project / "art" / "pixel"
    previous = read(config / "replay-v8-scale.json")["profiles"]
    c_specs = read(config / "stage3c-animation.json")["assets"]
    b_specs = read(config / "stage3b-animation.json")["sheets"]
    a_atlases = read(config / "stage3a-animation.json")["actor_atlases"]
    e_specs = read(config / "stage4b-assets.json")
    e_manifest_path = art / "stage4b" / "manifest.json"
    e_installed = read(e_manifest_path)["assets"] if e_manifest_path.is_file() else {}
    e_inputs = {path.name.casefold(): path for path in raw_dir.rglob("*.png")} if raw_dir else {}
    result = {"revision": 3, "profiles": {}}
    for name, world_height in HEIGHTS.items():
        base = name.rstrip("23")
        rates = {}

        def register(key, reference, size, cell=0):
            source = art / f"{reference}.png"
            if source.is_file():
                height = height_with_hair_horns(source, size, cell)
                rates[key] = calibration_record(height, world_height, reference, cell)

        legacy = "stage2-fy-phase2" if name == "fy2" else f"stage1-{base}-motion"
        register(f"{base}-motion", f"stage1-{base}-motion", (128, 112))
        register(f"{base}-combat", legacy, (128, 112))
        register("stage2-fy-phase2", "stage2-fy-phase2", (128, 112))
        register("stage2-air-throw", "stage2-air-throw", (128, 112), 5 if base == "fy" else 11)
        for tail in ("j", "super") if base == "fy" else ("j",):
            register(f"{base}-{tail}", legacy, (128, 112))
        for atlas in a_atlases:
            if atlas.startswith(base + "-"):
                key = f"stage3a/{atlas}"
                reference = key if atlas.endswith("-normal-a") else f"stage3a/{base}-normal-a"
                register(key, reference if (art / f"{reference}.png").is_file() else legacy, (128, 112))
        for item in b_specs.values():
            key = f"stage3b/{item['key']}"
            if item["type"] == "actor" and (item["key"].startswith(base + "-") or item["key"] == "hit-reactions"):
                source = key if item["key"] != "hit-reactions" else legacy
                register(key, source, (128, 112))
        for item in c_specs:
            if item["kind"] != "body" or item["who"] != name:
                continue
            atlas = item["id"]
            key = f"stage3c/{atlas}"
            if not (art / f"{key}.png").is_file():
                continue
            if re.search(r"-(j[1-5]|walk|hand-cast)$", atlas):
                register(key, key, (128, 128))
            elif atlas.endswith("-states"):
                register(key, key, (128, 128), 7)
            else:
                reference = f"stage3c/C-{name}-j1"
                if (art / f"{reference}.png").is_file():
                    register(key, reference, (128, 128))
                else:
                    register(key, legacy, (128, 112))
        e_items = {item["id"]: item for item in e_specs if item["profile"] == name and item["kind"] != "fx"}
        for atlas, item in e_items.items():
            key = f"stage4b/{atlas}"
            runtime_file = art / f"{key}.png"
            raw = e_inputs.get(item["file"].casefold())
            if not runtime_file.is_file() and raw is None:
                continue
            ref_id = item.get("calibration_ref", f"E-{name}-idle" if item["kind"] == "link" else atlas)
            ref_item = e_items[ref_id]
            ref_key = f"stage4b/{ref_id}"
            ref_runtime = art / f"{ref_key}.png"
            ref_cell = int(ref_item.get("standing_cell", 0))
            raw_reference = e_inputs.get(ref_item["file"].casefold())
            runtime_hash = e_installed.get(atlas, {}).get("runtime_sha256", {}).get(atlas, "")
            if raw_reference is not None:
                # Match the importer's nearest-neighbor half-size runtime image.
                with Image.open(raw_reference) as original:
                    tile_width, tile_height = ref_item["cell"]
                    x, y = ref_cell % ref_item["columns"] * tile_width, ref_cell // ref_item["columns"] * tile_height
                    alpha = original.convert("RGBA").crop((x, y, x+tile_width, y+tile_height)).resize((128,128), Image.Resampling.NEAREST).getchannel("A")
                    bounds = alpha.point(lambda value: 255 if value >= 128 else 0).getbbox()
                if not bounds or bounds[3] - bounds[1] < 32:
                    raise ValueError(f"{raw_reference.name} has no standing silhouette")
                height = bounds[3] - bounds[1]
                runtime_hash = ""
            elif ref_runtime.is_file():
                height = height_with_hair_horns(ref_runtime, (128, 128), ref_cell)
            else:
                # A partial E drop can arrive before its matching idle sheet.
                ref_key, ref_cell = key, 0
                height = height_with_hair_horns(runtime_file, (128, 128), 0)
            rates[key] = calibration_record(height, world_height, ref_key, ref_cell, runtime_hash)
        idle_key = f"stage4b/E-{name}-idle"
        actual_idle = rates.get(idle_key, rates.get(f"stage3c/C-{name}-j1", rates[f"{base}-motion"]))
        projected = actual_idle["height_with_hair_horns"] * actual_idle["atlas_scale"] * NORMAL_ZOOM * 720 / 600
        if not MIN_SCREEN_RATIO <= projected / 720 <= MAX_SCREEN_RATIO:
            raise ValueError(f"{name} standing silhouette is out of range at 720p: {projected:.2f} px")
        c_reference = [record for key, record in rates.items() if key.startswith("stage3c/") and record["reference"] == key]
        delta = max((abs(record["height_with_hair_horns"] * record["atlas_scale"]
                         * NORMAL_ZOOM * 720 / 600 / projected - 1.0) for record in c_reference), default=0.0)
        if delta > 0.05:
            raise ValueError(f"{name} E/C stance mismatch: {delta:.2%}")
        print(f"{name}: {projected:.2f}/720 px ({projected/720:.2%}), {len(rates)} atlas scales, "
              f"{len(c_reference)} measured C references, max E/C stance delta {delta:.3%}")
        result["profiles"][name] = {
            "world_standing_height": world_height,
            "legacy_root": previous[name]["legacy_root"],
            "replay_v7": previous[name]["replay_v7"],
            "fallback_atlas_scale": rates[f"{base}-motion"]["atlas_scale"],
            "v4_atlas_scale": 1.0,
            "atlases": rates,
        }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("assets", nargs="?", type=Path, help="optional directory of original E PNGs")
    parser.add_argument("--check", action="store_true", help="fail if the checked-in configuration differs")
    args = parser.parse_args()
    destination = PROJECT / "data" / "config" / "fighter-scale.json"
    try:
        result = calibrate(PROJECT, args.assets)
        if args.check:
            if read(destination) != result:
                parser.exit(1, "fighter-scale.json is out of date\n")
            print("STAGE4D_SCALE_CHECK_PASS")
        else:
            temporary = destination.with_suffix(".json.new")
            temporary.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
            temporary.replace(destination)
            print("STAGE4D_SCALE_CALIBRATION_PASS")
    except (OSError, ValueError, KeyError) as error:
        parser.exit(2, f"Scale calibration failed: {error}\n")


if __name__ == "__main__":
    main()
