"""Import numbered pixel sheets from a directory or ZIP. Requires Pillow 10+."""

import argparse
import hashlib
import json
import math
import re
from collections import deque
from pathlib import Path
from shutil import copy2, rmtree
from statistics import median
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZipFile

from PIL import Image, ImageDraw, ImageFilter, ImageOps, UnidentifiedImageError


ACTOR = (128, 112)
VFX = (128, 96)
NEAREST = Image.Resampling.NEAREST
HEROES = ("fy", "lg")
UI_PIECES = {
    "hp_frame": (0.035, 0.025, 0.971, 0.271),
    "qi_frame": (0.025, 0.434, 0.537, 0.564),
    "river_frame": (0.55, 0.434, 0.985, 0.562),
    "assist_hex": (0.169, 0.561, 0.325, 0.820),
    "timer_frame": (0.375, 0.561, 0.803, 0.820),
    "btn_normal": (0.124, 0.819, 0.494, 0.987),
    "btn_hover": (0.522, 0.819, 0.899, 0.987),
}


def detect_matte(image):
    rgba = image.convert("RGBA")
    w, h = rgba.size
    corners = [rgba.getpixel(p) for p in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1))]
    if median(pixel[3] for pixel in corners) < 128:
        return None
    r, g, b = (median(pixel[c] for pixel in corners) for c in range(3))
    if g - max(r, b) > 60:
        return "green"
    if min(r, b) - g > 60:
        return "magenta"
    if max(r, g, b) < 20:
        return "black"
    return None


def remove_matte(image):
    matte = detect_matte(image)
    image = image.convert("RGBA")
    if matte is None:
        return image
    pixels = []
    read_pixels = getattr(image, "get_flattened_data", image.getdata)
    for r, g, b, a in read_pixels():
        if matte == "black":
            if max(r, g, b) <= 9:
                a = 0
        elif matte == "green":
            spread = g - max(r, b)
            if g >= 105 and spread >= 65:
                a = 0
            elif spread > 16:
                g = max(r, b) + 16
        else:
            spread = min(r, b) - g
            if min(r, b) >= 145 and spread >= 85:
                a = 0
            elif spread > 28:
                r, b = min(r, g + 28), min(b, g + 28)
        pixels.append((r, g, b, a) if a else (0, 0, 0, 0))
    image.putdata(pixels)
    return image


def content(image):
    bounds = image.getbbox(alpha_only=True)
    if bounds is None:
        raise ValueError("切格没有可见内容")
    return image.crop(bounds)


def cells(image, cols, rows):
    w, h = image.size
    return [
        content(image.crop((x * w // cols, y * h // rows, (x + 1) * w // cols, (y + 1) * h // rows)))
        for y in range(rows) for x in range(cols)
    ]


def fit(image, w, h, scale=None):
    factor = min(w / image.width, h / image.height)
    if scale is not None:
        factor = min(factor, scale)
    return image.resize((max(1, round(image.width * factor)), max(1, round(image.height * factor))), NEAREST)


def centered(image, size):
    canvas = Image.new("RGBA", size)
    canvas.paste(image, ((size[0] - image.width) // 2, (size[1] - image.height) // 2))
    return canvas


def actor_frame(sprite, scale):
    sprite = fit(sprite, 124, 104, scale)
    silhouette = Image.new("RGBA", ACTOR)
    silhouette.paste(sprite, (64 - sprite.width // 2, 105 - sprite.height))
    outline = Image.new("RGBA", ACTOR, (8, 8, 12))
    outline.putalpha(silhouette.getchannel("A").filter(ImageFilter.MaxFilter(3)))
    return Image.alpha_composite(outline, silhouette)


def atlas(frames, cols, size):
    w, h = size
    result = Image.new("RGBA", (cols * w, ((len(frames) + cols - 1) // cols) * h))
    for i, frame in enumerate(frames):
        result.paste(frame, (i % cols * w, i // cols * h))
    return result


def numbered(source, prefix, optional=False, background=False):
    pattern = re.compile(rf"^{prefix}(?!\d)", re.I)
    matches = [file for file in source.rglob("*") if file.is_file() and file.suffix.lower() == ".png" and pattern.match(file.stem)]
    if optional and not matches:
        return None
    if len(matches) != 1:
        raise ValueError(f"{prefix} 需要唯一一张 PNG，找到 {len(matches)} 张")
    with Image.open(matches[0]) as image:
        return image.convert("RGB") if background else remove_matte(image)


def components(mask):
    w, h = mask.size
    pixels = bytearray(mask.tobytes())
    for start, value in enumerate(pixels):
        if not value:
            continue
        pixels[start] = 0
        pending = deque([start])
        area = 0
        x0 = x1 = start % w
        y0 = y1 = start // w
        while pending:
            index = pending.popleft()
            x, y = index % w, index // w
            area += 1
            x0, x1 = min(x0, x), max(x1, x)
            y0, y1 = min(y0, y), max(y1, y)
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < w and 0 <= ny < h and pixels[ny * w + nx]:
                    pixels[ny * w + nx] = 0
                    pending.append(ny * w + nx)
        yield area, (x0, y0, x1 + 1, y1 + 1)


def ui_parts(sheet, target):
    target.mkdir(parents=True)
    for name, box in UI_PIECES.items():
        region = sheet.crop(tuple(round(n * sheet.size[i % 2]) for i, n in enumerate(box)))
        alpha = region.getchannel("A")
        parts = sorted(components(alpha), reverse=True)
        if not parts:
            raise ValueError(f"HUD 组件为空：{name}")
        _, (x0, y0, x1, y1) = parts[0]
        region = region.crop((max(x0 - 2, 0), max(y0 - 2, 0), min(x1 + 2, region.width), min(y1 + 2, region.height)))
        fit(region, 480 if name == "hp_frame" else 320, 96).save(target / f"{name}.png")


def save_effect(sheet, path, rows):
    images = [centered(fit(frame, *VFX), VFX) for frame in cells(sheet, 4, rows)]
    atlas(images, 4, VFX).save(path)


def stage1(source, target):
    for hero, number in zip(HEROES, (1, 2)):
        stand, front, _ = cells(numbered(source, f"{number:02}"), 3, 1)
        fit(stand, 164, 244).save(target / f"stand_{hero}.png")
        _, silhouette = max(components(front.getchannel("A")))
        front = front.crop(silhouette)
        head_height = round(front.height * (0.34 if hero == "fy" else 0.45))
        head = content(front.crop((0, 0, front.width, head_height)))
        centered(fit(head, 59, 59), (64, 64)).save(target / f"face_{hero}.png")
    for hero, first in zip(HEROES, (3, 5)):
        motion, combat = [cells(numbered(source, f"{n:02}"), 4, 3) for n in (first, first + 1)]
        scale = 96 / max(frame.height for frame in motion + combat)
        for name, frames in (("motion", motion), ("combat", combat)):
            atlas([actor_frame(frame, scale) for frame in frames], 4, ACTOR).save(target / f"stage1-{hero}-{name}.png")
    for n, name, rows in ((7, "vfx_fy", 3), (8, "vfx_fy_ult", 2), (9, "vfx_lg", 3), (10, "vfx_common", 2)):
        save_effect(numbered(source, f"{n:02}"), target / f"{name}.png", rows)
    hud = numbered(source, "11")
    fit(content(hud), 512, 340).save(target / "hud_kit.png")
    ui_parts(hud, target / "ui")
    for hero, cut in zip(HEROES, cells(numbered(source, "12"), 1, 2)):
        fit(cut, 640, 238).save(target / f"cutin_{hero}.png")


def optional_select_parts(sheet, target):
    boxes = [box for area, box in components(sheet.getchannel("A")) if area > 250]
    boxes = [box for box in boxes if (box[2] - box[0]) > 45 and (box[3] - box[1]) > 40]
    if len(boxes) < 7:
        return
    def width(box):
        return box[2] - box[0]
    def height(box):
        return box[3] - box[1]
    def area(box):
        return width(box) * height(box)
    modal = max(boxes, key=area)
    boxes.remove(modal)
    stage_picker = max(boxes, key=lambda box: width(box) / height(box))
    boxes.remove(stage_picker)
    backplates = sorted(sorted(boxes, key=area, reverse=True)[:2], key=lambda box: box[0])
    slots = sorted([box for box in boxes if box not in backplates], key=lambda box: box[0])[:3]
    target.mkdir(exist_ok=True)
    parts = zip(("select_slot", "select_p1", "select_p2", "select_left", "select_right", "modal", "stage_picker"),
                slots + backplates + [modal, stage_picker])
    for name, box in parts:
        fit(sheet.crop(box), 440, 400).save(target / f"{name}.png")


def stage2(source, target, complete=False):
    if complete:
        missing = [f"S2_{n:02}" for n in range(1, 11)
                   if unique_input(source, f"S2_{n:02}", ".png") is None]
        if missing:
            raise ValueError("完整 S2 缺少 " + "、".join(missing))
    for n, name in ((1, "stage2-fy-phase2"), (2, "stage2-air-throw"), (3, "stage2-assists")):
        sheet = numbered(source, f"S2_{n:02}", optional=True)
        if sheet is not None:
            frames = cells(sheet, 4, 3)
            scale = 96 / max(frame.height for frame in frames)
            atlas([actor_frame(frame, scale) for frame in frames], 4, ACTOR).save(target / f"{name}.png")
    effects = numbered(source, "S2_04", optional=True)
    if effects is not None:
        save_effect(effects, target / "vfx_assists.png", 2)
    portraits = numbered(source, "S2_05", optional=True)
    if portraits is not None:
        directory = target / "portraits"
        directory.mkdir()
        for name, image in zip(("big_fy", "win_fy", "big_lg", "win_lg"), cells(portraits, 2, 2)):
            fit(image, 286, 365).save(directory / f"{name}.png")
    faces = numbered(source, "S2_06", optional=True)
    if faces is not None:
        directory = target / "faces"
        directory.mkdir()
        names = ("fy", "fy_phase2", "lg", "lg_phase3", "bai", "hei", "qin", "cicada", "random", "locked", "score_on", "score_off")
        for name, image in zip(names, cells(faces, 4, 3)):
            centered(fit(image, 64, 64), (64, 64)).save(directory / f"{name}.png")
    for n, name in ((7, "title_bg"), (8, "ui_select_kit"), (9, "stage_wangting"), (10, "stage_tianting")):
        sheet = numbered(source, f"S2_{n:02}", optional=True, background=n != 8)
        if sheet is not None:
            if n == 8:
                fit(content(sheet), 600, 420).save(target / f"{name}.png")
                optional_select_parts(sheet, target / "ui")
            else:
                size = (640, 480) if n == 7 else (740, 430)
                sheet.resize(size, NEAREST).save(target / f"{name}.png")


STAGE3A_SHEETS = {
    "A02": "fy-run", "A03": "lg-run", "A04": "fy-air", "A05": "lg-air",
    "A06a": "fy-normal-a", "A06b": "fy-normal-b", "A07a": "lg-normal-a",
    "A07b": "lg-normal-b", "A08": "fy-five-swords-body",
    "A09": "five-swords-fx", "A10": "river-parry-fx",
}
STAGE3A_LAYERS = {
    "A11a": "wangting-far", "A11b": "wangting-mid", "A11c": "wangting-ground",
}
STAGE3A_FOOT = (64, 92)


def unique_input(source, prefix, suffix):
    pattern = re.compile(rf"^{re.escape(prefix)}(?:[-_. ]|$)", re.I)
    matches = [p for p in source.rglob("*") if p.is_file()
               and p.suffix.lower() == suffix and pattern.match(p.stem)]
    if len(matches) > 1:
        raise ValueError(f"{prefix} 需要唯一素材，找到 {len(matches)} 项")
    return matches[0] if matches else None


def fixed_cells(sheet, code):
    w, h = sheet.size
    if w % 4 or h % 2 or w != 2 * h:
        raise ValueError(f"{code} 需要 4×2 个等大正方形格")
    size = w // 4
    frames = [sheet.crop((x * size, y * size, (x + 1) * size, (y + 1) * size))
              for y in range(2) for x in range(4)]
    if any(f.getbbox(alpha_only=True) is None for f in frames):
        raise ValueError(f"{code} 存在空格")
    return frames


def whole_cell(frame, size, origin, destination, scale):
    return frame.transform(size, Image.Transform.AFFINE,
                           (1/scale, 0, origin[0] - destination[0]/scale,
                            0, 1/scale, origin[1] - destination[1]/scale),
                           resample=NEAREST)


def meaningful_alpha(frame):
    if min(frame.size) < 5:
        return False
    alpha = frame.getchannel("A")
    visible = alpha.point(lambda value: 255 if value >= 64 else 0)
    transparent = alpha.point(lambda value: 255 if value == 0 else 0)
    # Require an area in both masks. A stray pixel cannot validate a layer.
    interior = (2, 2, frame.width - 2, frame.height - 2)
    return all(mask.filter(ImageFilter.MinFilter(3)).crop(interior).getbbox()
               for mask in (visible, transparent))


def stage3a(source, target):
    target.mkdir()
    actor_sheets = {}
    missing = []
    for code, name in STAGE3A_SHEETS.items():
        path = unique_input(source, code, ".png")
        if path is None:
            missing.append(code)
            continue
        with Image.open(path) as image:
            frames = fixed_cells(remove_matte(image), code)
        if code in ("A09", "A10"):
            cells_out = [whole_cell(frame, VFX, (frame.width/2, frame.height/2),
                                    (VFX[0]/2, VFX[1]/2), min(VFX)/frame.height)
                         for frame in frames]
            atlas(cells_out, 4, VFX).save(target / f"{name}.png")
        else:
            actor_sheets[code] = frames

    # Fit the complete set with one transform. Measure extents against the shared root.
    scale = 0.42
    for frames in actor_sheets.values():
        for frame in frames:
            unit = frame.width/256
            x0, y0, x1, y1 = (value/unit for value in frame.getbbox(alpha_only=True))
            for span, room in ((128-x0, 63), (x1-128, 63), (216-y0, 91), (y1-216, 19)):
                if span > 0:
                    scale = min(scale, room/span)
    for code, frames in actor_sheets.items():
        cells_out = [whole_cell(frame, ACTOR, (frame.width/2, frame.height*216/256),
                                STAGE3A_FOOT, scale*256/frame.width) for frame in frames]
        atlas(cells_out, 4, ACTOR).save(target / f"{STAGE3A_SHEETS[code]}.png")

    if unique_input(source, "A01", ".png") is None:
        missing.append("A01")
    palm_path = unique_input(source, "A08", ".json")
    body = target / "fy-five-swords-body.png"
    palm_data = {}
    if body.exists() and palm_path is not None:
        palms = json.loads(palm_path.read_text(encoding="utf-8-sig"))
        if not isinstance(palms, list) or len(palms) != 8 or any(
            not isinstance(pair, list) or len(pair) != 2 or any(
                type(v) not in (float, int) or not math.isfinite(v) or not 0 <= v < 256 for v in pair
            ) for pair in palms
        ):
            raise ValueError("A08 掌心 JSON 需要八对 A08 原格坐标，原格归一至 256×256")
        palm_data["palms_atlas_px"] = [[64+(x-128)*scale, 92+(y-216)*scale] for x,y in palms]
    elif body.exists():
        missing.append("A08-palms.json")

    layer_size = None
    for code, name in STAGE3A_LAYERS.items():
        path = unique_input(source, code, ".png")
        if path is None:
            missing.append(code)
            continue
        with Image.open(path) as image:
            layer = image.convert("RGB") if code == "A11a" else remove_matte(image)
            if layer_size is not None and layer.size != layer_size:
                raise ValueError(f"{code} 与其它王庭层尺寸不一致")
            layer_size = layer.size
            if code != "A11a" and not meaningful_alpha(layer):
                raise ValueError(f"{code} 需要可见内容及透明区域")
            layer.thumbnail((1024, 600), NEAREST)
            layer.save(target / f"{name}.png")
    if missing:
        print("Stage 3A 素材待验：" + "、".join(sorted(missing)))
    return {"actor_scale_from_256": scale, "reference_received": "A01" not in missing, **palm_data}


def anchor_points(path, count):
    points = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(points, list) or len(points) != count or any(
        not isinstance(point, list) or len(point) != 2 or any(
            type(value) not in (int, float) or not math.isfinite(value) or not 0 <= value < 256
            for value in point
        ) for point in points
    ):
        raise ValueError(f"{path.name} 需要 {count} 对原格坐标，每格左上角为 (0,0)")
    return points


def stage3b_anchor_points(path, item):
    cells = item["anchor_cells"]
    if len(cells) != 1:
        return anchor_points(path, len(cells))
    value = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(value, dict) or type(value.get("frame")) is not int or value["frame"] != cells[0]:
        raise ValueError(f"{path.name} 需要标注第 {cells[0]} 格")
    point = value.get("xy")
    if (not isinstance(point, list) or len(point) != 2
        or any(type(v) not in (int, float) or not math.isfinite(v) or not 0 <= v < 256 for v in point)
        or value.get("mirrored_xy") != [255 - point[0], point[1]]
        or not isinstance(value.get("point"), str) or not value["point"].strip()):
        raise ValueError(f"{path.name} 需要有效的 point、xy 和 mirrored_xy，镜像为 [255−x,y]")
    return [point]


def mark_anchors(sheet, cells, points, size):
    overlay = sheet.copy()
    draw = ImageDraw.Draw(overlay)
    for cell, (x, y) in zip(cells, points):
        x = round(x + cell % 4 * size[0])
        y = round(y + cell // 4 * size[1])
        draw.line((x - 5, y, x + 5, y), fill="#ffd64a", width=1)
        draw.line((x, y - 5, x, y + 5), fill="#ffd64a", width=1)
    return overlay


def stage3b(source, target, config, previews=None):
    target.mkdir()
    missing = []
    manifest = {"sheets": {}, "anchors": {}, "anchor_sha256": {}}
    a_scale = config["actor_scale"]
    for code, item in config["sheets"].items():
        key = item["key"]
        filename = f"{code}-{key}.png"
        path = unique_input(source, code, ".png")
        anchor_path = unique_input(source, code, ".json") if "anchor" in item else None
        points = None
        if "anchor" in item:
            name = item["anchor_file"]
            if anchor_path is None:
                missing.append(f"{code} {name} → {item['slots']}")
            else:
                if anchor_path.name != name:
                    raise ValueError(f"{code} 锚点文件应为 {name}")
                points = stage3b_anchor_points(anchor_path, item)
                converted = [[round(STAGE3A_FOOT[i] + (value - (128, 216)[i]) * a_scale, 4)
                              for i, value in enumerate(point)] for point in points]
                if any(not 0 <= value < ACTOR[i] for point in converted for i, value in enumerate(point)):
                    raise ValueError(f"{name} 有锚点落在运行格之外")
                manifest["anchors"][key] = dict(zip(map(str, item["anchor_cells"]), converted))
                manifest["anchor_sha256"][key] = hashlib.sha256(anchor_path.read_bytes()).hexdigest()
        if path is None:
            missing.append(f"{code} {filename} → {item['slots']}")
            continue
        if path.name != filename:
            raise ValueError(f"{code} 文件名应为 {filename}，实际为 {path.name}")
        with Image.open(path) as image:
            if image.size != (1024, 512):
                raise ValueError(f"{filename} 需要 1024×512，实际为 {image.size}")
            sheet = image.convert("RGBA")
            frames = fixed_cells(sheet, code)
        actor = item["type"] == "actor"
        size = ACTOR if actor else VFX
        origin = (128, 216 if actor else 128)
        destination = STAGE3A_FOOT if actor else (64, 48)
        scale = a_scale if actor else min(VFX) / 256
        rendered = []
        for index, frame in enumerate(frames):
            bounds = frame.getbbox(alpha_only=True)
            if not meaningful_alpha(frame) or any(edge in (0, 256) for edge in bounds):
                raise ValueError(f"{filename} 格 {index} 需要有效内容及四周透明边")
            cell = whole_cell(frame, size, origin, destination, scale)
            expected = [destination[i % 2] + (edge - origin[i % 2]) * scale
                        for i, edge in enumerate(bounds)]
            if cell.getbbox(alpha_only=True) is None or any(
                expected[i] < 0 or expected[i + 2] > size[i] for i in range(2)
            ):
                raise ValueError(f"{filename} 格 {index} 按统一锚点缩放后超界或为空")
            rendered.append(cell)
        output = target / f"{key}.png"
        atlas(rendered, 4, size).save(output, optimize=True)
        manifest["sheets"][code] = {"source": filename, "source_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                                     "runtime": f"res://art/pixel/stage3b/{output.name}",
                                     "runtime_sha256": hashlib.sha256(output.read_bytes()).hexdigest()}
        if points is not None and previews is not None:
            previews.mkdir(exist_ok=True)
            mark_anchors(sheet, item["anchor_cells"], points, (256, 256)).save(previews / f"{code}-source.png")
            with Image.open(output) as runtime_image:
                mark_anchors(runtime_image, item["anchor_cells"], converted, size).save(previews / f"{code}-atlas.png")
    return manifest, missing


def install_stage3b(staged, destination, manifest, config):
    lock = destination.with_name(".stage3b-install")
    backup = destination.with_name(".stage3b-previous")
    lock.mkdir()
    try:
        if backup.exists():
            if destination.exists():
                rmtree(backup)
            else:
                backup.rename(destination)
        previous_manifest = destination / "manifest.json"
        if previous_manifest.exists():
            previous = json.loads(previous_manifest.read_text(encoding="utf8"))
            for code, item in config["sheets"].items():
                key = item["key"]
                previous_png = destination / f"{key}.png"
                previous_record = previous["sheets"].get(code)
                if previous_record is None:
                    continue
                incoming_record = manifest["sheets"].get(code)
                if incoming_record is not None:
                    if incoming_record["source_sha256"] != previous_record["source_sha256"]:
                        continue
                elif previous_png.is_file():
                    copy2(previous_png, staged / previous_png.name)
                    manifest["sheets"][code] = previous_record
                else:
                    continue
                if key not in manifest["anchors"] and key in previous["anchors"]:
                    manifest["anchors"][key] = previous["anchors"][key]
                    if key in previous.get("anchor_sha256", {}):
                        manifest["anchor_sha256"][key] = previous["anchor_sha256"][key]
        (staged / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
        if destination.exists():
            destination.rename(backup)
        try:
            staged.rename(destination)
        except OSError:
            if backup.exists() and not destination.exists():
                backup.rename(destination)
            raise
        if backup.exists():
            rmtree(backup)
    finally:
        lock.rmdir()


def stage3c(source, target, specification, previews=None):
    assets = {item["file"]: item for item in specification["assets"]}
    files = {}
    for path in source.rglob("*.png"):
        if not path.name.lower().startswith("c-"):
            continue
        if path.name not in assets or path.name in files:
            raise ValueError(f"未知或重复的成图文件：{path.name}")
        files[path.name] = path
    points_files = {}
    for path in source.rglob("C-*-anchors.json"):
        code = path.name.removesuffix("-anchors.json")
        if code + ".png" not in files or code in points_files:
            raise ValueError(f"标点文件缺少对应成图或重复：{path.name}")
        points_files[code] = path
    target.mkdir(parents=True, exist_ok=True)
    installed = {}
    missing = []
    source_size = tuple(specification["actor_cell_source"])
    body_size = tuple(specification["actor_cell_runtime"])
    source_foot = tuple(specification["actor_foot_source"])
    body_foot = tuple(specification["actor_foot_runtime"])
    ratios = tuple(dst / src for dst, src in zip(body_size, source_size))
    if source_size != (256, 256) or tuple(v * r for v, r in zip(source_foot, ratios)) != body_foot:
        raise ValueError("Stage 3C 身体格和脚底必须对应原格的完整缩放")
    for name, item in assets.items():
        code = item["id"]
        if name not in files:
            missing.append(code)
            continue
        rows = int(item["layout"].split("x")[1])
        path = files[name]
        with Image.open(path) as original:
            if original.format != "PNG" or original.size != (1024, 256 * rows):
                raise ValueError(f"{name} 应为 1024×{256 * rows} 的 PNG")
            sheet = remove_matte(original)
        frames = [sheet.crop((x*256, y*256, (x+1)*256, (y+1)*256))
                  for y in range(rows) for x in range(4)]
        if not all(meaningful_alpha(frame) for frame in frames):
            raise ValueError(f"{name} 有空格或未分离的底色")
        body = item["kind"] == "body"
        size = body_size if body else ((64, 64) if item["kind"] == "icon" else (128, 128))
        if body:
            frames = [frame.resize(size, NEAREST) for frame in frames]
        else:
            frames = [centered(fit(content(frame), *size), size) for frame in frames]
        output = atlas(frames, 4, size)
        metadata = {"source_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                    "runtime_sha256": "", "anchors": {}}
        requested = item.get("anchor_cells", [])
        if code in points_files:
            if not requested:
                raise ValueError(f"{code} 未定义施法锚点")
            points = anchor_points(points_files[code], len(requested))
            converted = [(x * ratios[0], y * ratios[1]) for x, y in points]
            if not body or any(not (0 <= x < size[0] and 0 <= y < size[1]) for x, y in converted):
                raise ValueError(f"{code} 的手掌标点超出运行格")
            metadata["anchors"] = dict(zip(map(str, requested), converted))
            if previews:
                previews.mkdir(parents=True, exist_ok=True)
                mark_anchors(output, requested, converted, size).save(previews / f"{code}.png")
                mark_anchors(sheet, requested, points, source_size).save(previews / f"{code}-source.png")
                mirrored = atlas([ImageOps.mirror(frame) for frame in frames], 4, size)
                mark_anchors(mirrored, requested, [(size[0] - 1 - x, y) for x,y in converted], size).save(
                    previews / f"{code}-mirrored.png"
                )
        elif requested:
            missing.append(code + "-anchors.json")
        runtime = target / name
        output.save(runtime, optimize=True)
        metadata["runtime_sha256"] = hashlib.sha256(runtime.read_bytes()).hexdigest()
        installed[code] = metadata
    return installed, missing


def install_stage3c(staged, destination, installed, cell_size):
    if not installed:
        return
    destination.mkdir(parents=True, exist_ok=True)
    manifest_path = destination / "manifest.json"
    assets = {}
    if manifest_path.exists():
        previous = json.loads(manifest_path.read_text(encoding="utf8"))
        assets = previous["assets"]
        if previous.get("actor_cell_runtime") != cell_size and assets.keys() - installed.keys():
            raise ValueError("身体格尺寸已变更，请先完整重导现有 Stage 3C 图集")
    assets.update(installed)
    for path in staged.glob("*.png"):
        path.replace(destination / path.name)
    manifest_pending = destination / ".manifest.pending"
    manifest_pending.write_text(json.dumps({"actor_cell_runtime": cell_size, "assets": assets}, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    manifest_pending.replace(manifest_path)


def stage4(source, target, specification):
    assets = {entry["raw"]: entry for entry in specification["assets"]}
    imported = {}
    target.mkdir()
    for path in sorted(source.rglob("*.png")):
        if not re.match(r"D[0-9]", path.name, re.IGNORECASE):
            continue
        item = assets.get(path.name)
        if item is None or item["id"] in imported:
            raise ValueError(f"未知或重复的 D 图：{path.name}")
        with Image.open(path) as original:
            if original.format != "PNG" or original.size != tuple(item["size"]):
                raise ValueError(f"{path.name} 格式应为 {item['size']} 的 PNG")
            image = original.convert("RGBA")
        check = item["alpha_check"]
        alpha = image.getchannel("A")
        if check == "opaque" and alpha.getextrema() != (255, 255):
            raise ValueError(f"{path.name} 远景须全幅不透明")
        if check == "open_center":
            center = alpha.crop((image.width // 4, 0, image.width * 3 // 4, item["baseline"]))
            if not meaningful_alpha(image) or center.histogram()[0] < center.width * center.height * 0.8:
                raise ValueError(f"{path.name} 中景须保留中央透明区域")
        if check == "ground":
            baseline = item["baseline"]
            if alpha.crop((0, 0, image.width, baseline)).getbbox() or alpha.crop(
                (0, baseline, image.width, baseline + 1)
            ).getextrema()[0] < 128:
                raise ValueError(f"{path.name} 地面须从第 {baseline} 行连续开始")
        if check in ("isolated", "frame") and alpha.getextrema()[0] >= 128:
            image = remove_matte(image)
        textures = {}
        for key, (x, y, width, height) in item["outputs"].items():
            part = image.crop((x, y, x + width, y + height))
            grid = item.get("grid")
            if grid:
                cell_w, cell_h = item["cell"]
                frames = [part.crop((cx * cell_w, cy * cell_h, (cx+1) * cell_w, (cy+1) * cell_h))
                          for cy in range(grid[1]) for cx in range(grid[0])]
            else:
                frames = [part]
            if check in ("isolated", "frame") and not all(meaningful_alpha(frame) for frame in frames):
                raise ValueError(f"{path.name} 存在空格或未分离底色")
            if check == "frame":
                for frame in frames[:2]:
                    central = frame.getchannel("A").crop((80, 80, 176, 176))
                    if central.histogram()[0] < central.width * central.height * 0.85:
                        raise ValueError(f"{path.name} 普通与焦点框中心应透明")
            runtime = target / f"{key}.png"
            part.save(runtime, optimize=True)
            textures[key] = hashlib.sha256(runtime.read_bytes()).hexdigest()
        imported[item["id"]] = {
            "source_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "runtime_sha256": textures,
            "alpha_check": check,
        }
    return imported


def stage4_existing(destination, specification, replacing):
    path = destination / "manifest.json"
    if not path.exists():
        return {}
    manifest = json.loads(path.read_text(encoding="utf8"))
    records = manifest.get("assets")
    if manifest.get("version") != specification["version"] or not isinstance(records, dict):
        raise ValueError("Stage 4 安装清单版本或格式错误")
    specs = {entry["id"]: entry for entry in specification["assets"]}
    for code, record in records.items():
        if code not in specs:
            raise ValueError(f"未知的图集安装项：{code}")
        if code in replacing:
            continue
        hashes = record.get("runtime_sha256", {})
        if hashes.keys() != specs[code]["outputs"].keys():
            raise ValueError(f"{code} 的运行键不完整")
        for key, digest in hashes.items():
            texture = destination / f"{key}.png"
            if not texture.is_file() or hashlib.sha256(texture.read_bytes()).hexdigest() != digest:
                raise ValueError(f"{code} 的运行纹理缺失或哈希不符：{key}")
    return records


def install_stage4(staged, destination, specification, imported, landmarks=None):
    lock = destination.with_name(f".{destination.name}-install")
    backup = destination.with_name(f".{destination.name}-previous")
    lock.mkdir()
    try:
        if backup.exists():
            if destination.exists():
                rmtree(backup)
            else:
                backup.rename(destination)
        existing = stage4_existing(destination, specification, imported)
        if not imported:
            return existing
        for code, record in existing.items():
            if code not in imported:
                for key in record["runtime_sha256"]:
                    copy2(destination / f"{key}.png", staged / f"{key}.png")
        for path in destination.glob("*.png.import"):
            if (staged / path.name.removesuffix(".import")).exists():
                copy2(path, staged / path.name)
        records = {**existing, **imported}
        if landmarks is not None:
            points = stage4b_installed_landmarks(destination, existing, imported)
            points.update(landmarks)
            for key in points:
                source = destination / f"{key}-anchors.json"
                sidecar = staged / source.name
                if source.is_file() and key not in imported:
                    copy2(source, sidecar)
            (staged / "landmarks.json").write_text(json.dumps(points, indent=2) + "\n", encoding="utf8")
        manifest = {"version": specification["version"], "assets": records}
        (staged / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf8")
        if destination.exists():
            destination.rename(backup)
        try:
            staged.rename(destination)
        except OSError:
            if backup.exists():
                backup.rename(destination)
            raise
        if backup.exists():
            rmtree(backup)
        return records
    finally:
        lock.rmdir()


def stage4b_markers(path, item):
    fields = ("origin", "direction", "target", "ground") if item["kind"] in ("fx", "vfx_mega") else (
        "foot", "brow", "chin", "shoulder_front", "shoulder_back", "hip", "palm", "temple_left", "temple_right"
    )
    if path is None:
        return []
    cells = json.loads(path.read_text(encoding="utf-8-sig"))
    width, height = item["cell"]
    count = item["columns"] * item["rows"]
    if not isinstance(cells, list) or len(cells) != count:
        raise ValueError(f"{path.name} 需要 {count} 格标点")
    for index, markers in enumerate(cells):
        if not isinstance(markers, dict) or not all(key in markers for key in fields):
            raise ValueError(f"{path.name} 第 {index} 格缺少 {'、'.join(fields)}")
        for key, point in markers.items():
            if (not isinstance(point, list) or len(point) != 2
                or any(type(v) not in (int, float) or not math.isfinite(v) for v in point)
                or not (0 <= point[0] <= width and 0 <= point[1] <= height)):
                raise ValueError(f"{path.name} 第 {index} 格 {key} 坐标越界")
        if item["kind"] in ("fx", "vfx_mega") and markers["origin"] == markers["direction"]:
            raise ValueError(f"{path.name} 第 {index} 格起点和朝向重合")
    return cells


def stage4c_fx_anchors(frames):
    """Register right-facing FX to the visible centerline and ground of each cell."""
    points = []
    for frame in frames:
        left, top, right, bottom = frame.getchannel("A").point(lambda alpha: 255 if alpha >= 32 else 0).getbbox()
        middle_y = (top + bottom - 1) / 2
        middle_x = (left + right - 1) / 2
        points.append({
            "origin": [left, middle_y],
            "direction": [max(left + 1, right - 1), middle_y],
            "target": [middle_x, middle_y],
            "ground": [middle_x, bottom - 1],
        })
    return points


def stage4b_landmark_hash(points):
    return hashlib.sha256(json.dumps(points, sort_keys=True).encode("utf8")).hexdigest()


def stage4b_installed_landmarks(destination, records, replacing):
    path = destination / "landmarks.json"
    stored = json.loads(path.read_text(encoding="utf8")) if path.is_file() else {}
    result = {}
    for key, record in records.items():
        if key in replacing or not record.get("landmark_sha256"):
            continue
        points = stored.get(key)
        if points is None or stage4b_landmark_hash(points) != record["landmark_sha256"]:
            raise ValueError(f"{key} 标点丢失或哈希不符")
        result[key] = points
    return result


def stage5c_stage4b_replacements(root, items, pending):
    enhanced = json.loads((root / "data/config/stage5c-atlases.json").read_text(encoding="utf8"))
    enhanced_by_id = {item["id"]: item for item in enhanced["sheets"] if item["kind"] == "body"}
    by_id = {item["id"]: item for item in items}
    verified = set()
    for key in pending:
        body = enhanced_by_id.get(key)
        fx = by_id.get(by_id[key].get("stage5c_replacement"))
        if body is None and (fx is None or fx["kind"] != "vfx_mega"):
            continue
        item = body if body is not None else fx
        path = root / "assets/sprites/enhanced" / item["file"]
        if not path.is_file():
            continue
        width, height = (body["cell"], body["cell"]) if body is not None else fx["cell"]
        with Image.open(path) as image:
            if image.size != (width * item["columns"], height * item["rows"]):
                raise ValueError(f"{path.name} 图集尺寸与注册表不符")
            image.verify()
        if body is not None:
            marks = json.loads((root / body["landmarks"]).read_text(encoding="utf8"))["landmarks"]
            if len(marks) != item["columns"] * item["rows"]:
                raise ValueError(f"{key} 高清替代图集的标点数量不符")
        verified.add(key)
    return verified


E_EXTENDED_GRIDS = ((12, 1), (6, 2), (16, 1), (8, 2), (4, 4))


def stage4b_source_frames(path, item):
    width, height = item["cell"]
    layouts = ((item["columns"], item["rows"]),)
    if item["kind"] not in ("body_16", "vfx_mega"):
        layouts += E_EXTENDED_GRIDS
    with Image.open(path) as original:
        layout = next((grid for grid in layouts if original.size == (grid[0] * width, grid[1] * height)), None)
        if original.format != "PNG" or layout is None:
            accepted = "、".join(f"{cols * width}×{rows * height}" for cols, rows in layouts)
            raise ValueError(f"{path.name} 需要以下尺寸之一的 PNG：{accepted}")
        image = original.convert("RGBA")
    cols, rows = layout
    frames = [image.crop((x * width, y * height, (x + 1) * width, (y + 1) * height))
              for y in range(rows) for x in range(cols)]
    if any(not meaningful_alpha(frame) for frame in frames):
        raise ValueError(f"{path.name} 每格均须有有效图形和透明区域")
    return layout, frames


def stage4b_body_mask(frame):
    return frame.getchannel("A").point(lambda alpha: 255 if alpha >= 128 else 0)


def stage4b_idle_height(item, inputs, destination, items, installed):
    key = item.get("calibration_ref", f"E-{item['profile']}-idle")
    ref = items[key]
    standing = ref.get("standing_cell", 0)
    path = inputs.get((key, "image"))
    if path is not None:
        _, frames = stage4b_source_frames(path, ref)
        frame = frames[standing]
        multiplier = 1
    else:
        path = destination / f"{key}.png"
        record = installed.get(key, {})
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != record.get("runtime_sha256", {}).get(key):
            raise ValueError(f"{item['id']} 需要同批或已安装且通过校验的 {key}")
        cols = record.get("columns", ref["columns"])
        width, height = record.get("runtime_cell", (128, 128))
        x, y = (standing % cols) * width, (standing // cols) * height
        with Image.open(path) as idle:
            frame = idle.convert("RGBA").crop((x, y, x + width, y + height))
        multiplier = ref["cell"][1] / height
    bounds = stage4b_body_mask(frame).getbbox()
    if bounds is None:
        raise ValueError(f"{key} 的站姿格没有有效角色像素")
    return round((bounds[3] - bounds[1]) * multiplier)


def stage4b_air_markers(markers, transforms, source_cell):
    width, height = source_cell
    return [
        {key: [min(width, max(0, x * scale + dx)), min(height, max(0, y * scale + dy))]
         for key, (x, y) in points.items()}
        for points, (scale, dx, dy) in zip(markers, transforms)
    ]


def stage4b_air_frames(frames, standing_height):
    transforms = []
    for frame in frames:
        mask = stage4b_body_mask(frame)
        bounds = mask.getbbox()
        if bounds is None:
            raise ValueError("空中帧没有达到身高校准要求的角色像素")
        left, top, right, bottom = bounds
        height = bottom - top
        if height >= 0.88 * standing_height:
            transforms.append((1.0, (left, top, right, bottom), (0.0, 0.0)))
            continue
        visible = [(index % mask.width, index // mask.width)
                   for index, alpha in enumerate(mask.tobytes()) if alpha]
        cx = sum(x for x, _ in visible) / len(visible) + 0.5
        cy = sum(y for _, y in visible) / len(visible) + 0.5
        scale = standing_height / height
        bx0, by0, bx1, by1 = frame.getbbox(alpha_only=True)
        # Keep the alpha centroid fixed when possible and shift only to avoid clipping vertically.
        dx = (1 - scale) * cx
        dy = (1 - scale) * cy
        if (by1 - by0) * scale <= frame.height:
            dy = min(max(dy, -by0 * scale), frame.height - by1 * scale)
        else:
            dy = min(max(dy, -top * scale), frame.height - bottom * scale)
        transforms.append((scale, (bx0, by0, bx1, by1), (dx, dy)))
    # Wide silhouettes can extend past the original cell while keeping the same root and scale.
    left_pad = max(0, math.ceil(max(-bounds[0] * scale - offset[0] for scale, bounds, offset in transforms)))
    right_pad = max(0, math.ceil(max(bounds[2] * scale + offset[0] - frames[0].width for scale, bounds, offset in transforms)))
    left_pad += left_pad % 2
    right_pad += right_pad % 2
    canvas = (frames[0].width + left_pad + right_pad, frames[0].height)
    normalized = []
    marker_transforms = []
    for frame, (scale, _, (dx, dy)) in zip(frames, transforms):
        dx += left_pad
        normalized.append(whole_cell(frame, canvas, (0, 0), (dx, dy), scale))
        marker_transforms.append((scale, dx, dy))
    return normalized, left_pad, marker_transforms


def stage4b(source, target, destination, items):
    target.mkdir()
    names = {item["file"].casefold(): (item["id"], "image") for item in items}
    names.update({f"{item['id']}-anchors.json".casefold(): (item["id"], "anchors") for item in items})
    inputs = {}
    for path in sorted(source.rglob("*")):
        name = path.name.casefold()
        if not path.is_file() or not name.startswith("e-") or path.suffix.lower() not in (".png", ".json"):
            continue
        slot = names.get(name)
        if slot is None or slot in inputs:
            raise ValueError(f"未知或重复的 E 素材：{path.name}")
        inputs[slot] = path
    records = {}
    landmarks = {}
    item_by_id = {item["id"]: item for item in items}
    manifest_path = destination / "manifest.json"
    installed_records = json.loads(manifest_path.read_text(encoding="utf8"))["assets"] if manifest_path.is_file() else {}
    for item in items:
        key = item["id"]
        path = inputs.get((key, "image"))
        sidecar = inputs.get((key, "anchors"))
        source_hash = ""
        generated = []
        old = installed_records.get(key, {})
        cols, rows = item["columns"], item["rows"]
        record_layout = {}
        if path is None:
            if sidecar is None:
                continue
            installed = destination / f"{key}.png"
            if not installed.is_file():
                raise ValueError(f"{sidecar.name} 没有对应成图")
            if hashlib.sha256(installed.read_bytes()).hexdigest() != old.get("runtime_sha256", {}).get(key):
                raise ValueError(f"{key} 的已装运行图集哈希不符")
            source_hash = old["raw_sha256"]
            cols, rows = old.get("columns", cols), old.get("rows", rows)
            record_layout = {field: old[field] for field in ("columns", "rows", "runtime_cell", "root_x_offset", "air_transforms", "source_cell") if field in old}
            points = stage4b_markers(sidecar, {**item, "columns": cols, "rows": rows})
            if "air_transforms" in old:
                points = stage4b_air_markers(points, old["air_transforms"],
                                              old.get("source_cell", [v * 2 for v in old["runtime_cell"]]))
            copy2(installed, target / f"{key}.png")
        else:
            (cols, rows), frames = stage4b_source_frames(path, item)
            points = stage4b_markers(sidecar, {**item, "columns": cols, "rows": rows})
            if (cols, rows) != (item["columns"], item["rows"]):
                record_layout.update(columns=cols, rows=rows)
            if item.get("generate_anchors") and sidecar is None:
                generated = stage4c_fx_anchors(frames)
            if item["kind"] == "air":
                standing = stage4b_idle_height(item, inputs, destination, item_by_id, installed_records)
                frames, padding, transforms = stage4b_air_frames(frames, standing)
                source_cell = frames[0].size
                runtime_cell = source_cell
                record_layout.update(source_cell=list(source_cell), root_x_offset=padding, air_transforms=transforms)
                if points:
                    points = stage4b_air_markers(points, transforms, source_cell)
            else:
                runtime_cell = tuple(item.get("runtime_cell", (128, 128)))
            record_layout["runtime_cell"] = list(runtime_cell)
            runtime = Image.new("RGBA", (cols * runtime_cell[0], rows * runtime_cell[1]))
            runtime_frames = [frame if frame.size == runtime_cell else frame.resize(runtime_cell, NEAREST) for frame in frames]
            for index, frame in enumerate(runtime_frames):
                runtime.paste(frame, ((index % cols) * runtime_cell[0], (index // cols) * runtime_cell[1]))
            if item["kind"] in ("link", "strike", "body_16", "vfx_mega"):
                runtime_cells = [frame.tobytes() for frame in runtime_frames]
                if len(set(runtime_cells)) != len(runtime_cells):
                    raise ValueError(f"{path.name} 存在像素完全相同的动作格")
            runtime.save(target / f"{key}.png", optimize=True)
            source_hash = hashlib.sha256(path.read_bytes()).hexdigest()
        if sidecar is None:
            same_geometry = old.get("air_transforms") == record_layout.get("air_transforms")
            if same_geometry and old.get("raw_sha256") == source_hash and old.get("landmark_sha256"):
                points = stage4b_installed_landmarks(destination, {key: old}, {})[key]
        if generated and not points:
            points = generated
        if points and item.get("generate_anchors"):
            anchor_file = target / f"{key}-anchors.json"
            anchor_file.write_text(json.dumps(points, indent=2) + "\n", encoding="utf8")
        if points:
            landmarks[key] = points
        records[key] = {
            "raw_sha256": source_hash,
            "runtime_sha256": {key: hashlib.sha256((target / f"{key}.png").read_bytes()).hexdigest()},
            "landmark_sha256": stage4b_landmark_hash(points) if points else "",
            **record_layout,
        }
    return records, landmarks


def fallback_pack(art, target):
    for source, name, size in (
        ("poster", "fallback_title", (400, 300)), ("palace", "fallback_wangting", (480, 248)),
        ("rail", "fallback_rail", (400, 300)), ("floor", "fallback_floor", (400, 300)),
        ("edge", "fallback_edge", (400, 300)),
    ):
        with Image.open(art / f"{source}.png") as img:
            img.resize(size, NEAREST).save(target / f"{name}.png")
    with Image.open(art / "palace.png") as image:
        image = image.convert("RGB").resize((480, 248), NEAREST)
        ImageOps.colorize(ImageOps.grayscale(image), "#160f2b", "#c6a46f", "#545689").save(target / "fallback_tianting.png")
    frames = []
    for ally in range(3):
        for frame in range(4):
            name = "qin-support" if ally == 2 else f"ally-v2-{ally * 2}-{frame}"
            with Image.open(art / f"{name}.png") as source:
                frames.append(actor_frame(content(source.convert("RGBA")), 0.45))
    atlas(frames, 4, ACTOR).save(target / "assist_sheets.png")
    for i, name in enumerate(("bai", "hei", "qin")):
        sprite = content(frames[i * 4])
        head = sprite.crop((0, 0, sprite.width, max(1, round(sprite.height * 0.55))))
        centered(fit(content(head), 48, 48), (64, 64)).save(target / f"face_{name}.png")


def install(staged, destination):
    for result in staged.rglob("*.png"):
        relative = result.relative_to(staged)
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if len(relative.parts) == 1 and result.name.startswith("vfx_") and target.is_file():
            fallback = destination / "fallback" / result.name
            if not fallback.exists():
                fallback.parent.mkdir(exist_ok=True)
                copy2(target, fallback)
        result.replace(target)


def extract_images(archive, destination):
    with ZipFile(archive) as pack:
        for index, item in enumerate(pack.infolist()):
            name = Path(item.filename.replace("\\", "/")).name
            if item.is_dir() or Path(name).suffix.lower() not in (".png", ".json"):
                continue
            # Use generated local parent names so ZIP paths cannot escape the staging directory.
            parent = destination / str(index)
            parent.mkdir()
            (parent / name).write_bytes(pack.read(item))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--stage2", action="store_true", help="仅导入可用的 S2_01 至 S2_10")
    modes.add_argument("--stage2-complete", action="store_true", help="要求十张 S2 图完整")
    modes.add_argument("--stage3a", action="store_true", help="导入 A02 至 A11 的运行素材")
    modes.add_argument("--stage3b", action="store_true", help="校验并合并已到的 B01 至 B12 与锚点")
    modes.add_argument("--check-stage3b", action="store_true", help="只检查 B 图和锚点：0 齐全、2 缺项、3 格式错误")
    modes.add_argument("--stage3c", action="store_true", help="按 C 图清单增量导入")
    modes.add_argument("--check-stage3c", action="store_true", help="只读检查：0 齐全、2 缺项、3 格式错误")
    modes.add_argument("--stage4", action="store_true", help="增量导入 D01–D13")
    modes.add_argument("--check-stage4", action="store_true", help="只读检查 D 图：0 齐全、2 缺项、3 格式错误")
    modes.add_argument("--stage4b", "--stage4d", action="store_true", help="增量导入 E 图及标点（支持 #57–#67）")
    modes.add_argument("--check-stage4b", "--check-stage4d", action="store_true", help="只读检查 E 图：0 齐全、2 缺项、3 格式错误")
    parser.add_argument("--stage5c-release", action="store_true", help="检查 Stage 5C 正式包的高清替代图集")
    parser.add_argument("--anchor-previews", type=Path, help="将 Stage 3B 锚点十字预览保存至工程外")
    art = Path(__file__).resolve().parents[1] / "art"
    parser.add_argument("--output", type=Path, default=art / "pixel")
    args = parser.parse_args()
    if args.stage5c_release and not args.check_stage4b:
        parser.error("--stage5c-release 需要 --check-stage4b")
    if args.anchor_previews is not None:
        if not (args.stage3b or args.stage3c) or args.anchor_previews.resolve().is_relative_to(art.parent):
            parser.error("--anchor-previews 需要 --stage3b / --stage3c 与工程外目录")
    check_only = args.check_stage3b or args.check_stage3c or args.check_stage4 or args.check_stage4b
    if not check_only:
        args.output.mkdir(parents=True, exist_ok=True)
    try:
        with TemporaryDirectory(prefix=".pixel-import-", dir=None if check_only else args.output) as temp:
            root = Path(temp)
            source = args.source
            if source.suffix.lower() == ".zip":
                source = root / "source"
                source.mkdir()
                extract_images(args.source, source)
            elif not source.is_dir():
                raise ValueError(f"找不到输入目录：{source}")
            staged = root / "output"
            staged.mkdir()
            if args.stage4b or args.check_stage4b:
                items = json.loads((art.parent / "data/config/stage4b-assets.json").read_text(encoding="utf8"))
                specification = {"version": 1, "assets": [
                    {"id": item["id"], "outputs": {item["id"]: {}}} for item in items
                ]}
                target = staged / "stage4b"
                destination = args.output / "stage4b"
                imported, landmarks = stage4b(source, target, destination, items)
                if check_only:
                    existing = stage4_existing(destination, specification, imported)
                    stage4b_installed_landmarks(destination, existing, imported)
                    records = {**existing, **imported}
                else:
                    records = install_stage4(target, destination, specification, imported, landmarks)
                required = [item["id"] for item in items if not item.get("optional")]
                c_fx = [item["id"] for item in items if item.get("number", 0) in (55, 56)]
                d_slots = [item["id"] for item in items if item.get("number", 0) >= 57]
                missing = [key for key in required if key not in records]
                unmarked = [key for key in required if key in records and not records[key]["landmark_sha256"]]
                count = len(imported)
                installed = len(required) - len(missing)
                print(f"Stage 4B E 图 {installed}/{len(required)}，标点 {installed-len(unmarked)}/{len(required)}")
                if args.stage5c_release:
                    replacements = stage5c_stage4b_replacements(art.parent, items, missing)
                    missing = [key for key in missing if key not in replacements]
                    print(f"Stage 5C 高清替代图集 {len(replacements)} 项，Stage 4B 正式包覆盖 {len(required) - len(missing) - len(unmarked)}/{len(required)}")
                print(f"Stage 4C 可选 FX 图及标点 {sum(bool(records.get(key, {}).get('landmark_sha256')) for key in c_fx)}/{len(c_fx)}")
                print(f"Stage 4D 扩展槽已注册 {sum(key in records for key in d_slots)}/{len(d_slots)}")
                if missing:
                    print("缺图：" + "、".join(missing))
                if unmarked:
                    print("缺标点：" + "、".join(unmarked))
                if check_only:
                    return 2 if missing or unmarked else 0
            elif args.stage4 or args.check_stage4:
                specification = json.loads((art.parent / "data/config/stage4-assets.json").read_text(encoding="utf8"))
                target = staged / "stage4"
                destination = args.output / "stage4"
                imported = stage4(source, target, specification)
                if check_only:
                    records = {**stage4_existing(destination, specification, imported), **imported}
                else:
                    records = install_stage4(target, destination, specification, imported)
                missing = [entry["id"] for entry in specification["assets"] if entry["id"] not in records]
                count = len(imported)
                print(f"Stage 4 D 已有或通过检查 {len(records)}/{len(specification['assets'])}")
                if missing:
                    print("Stage 4 D 缺项：" + "、".join(missing))
                if check_only:
                    return 2 if missing else 0
            elif args.stage3c or args.check_stage3c:
                specification = json.loads((art.parent / "data/config/stage3c-animation.json").read_text(encoding="utf8"))
                previews = root / "previews" if args.anchor_previews else None
                imported, missing = stage3c(source, staged / "stage3c", specification, previews)
                count = len(imported)
                print(f"Stage 3C 通过图像格式检查 {count}/{len(specification['assets'])}")
                if missing:
                    print("Stage 3C 缺项：\n" + "\n".join(missing))
                if check_only:
                    return 2 if missing else 0
                install_stage3c(staged / "stage3c", args.output / "stage3c", imported, specification["actor_cell_runtime"])
                if previews and previews.exists():
                    args.anchor_previews.mkdir(parents=True, exist_ok=True)
                    for preview in previews.iterdir():
                        copy2(preview, args.anchor_previews / preview.name)
            elif args.stage3a:
                config = stage3a(source, staged / "stage3a")
                runtime = args.output / "stage3a"
                if runtime.exists():
                    missing_previous = [p.name for p in runtime.glob("*.png")
                                        if not (staged / "stage3a" / p.name).is_file()]
                    if missing_previous:
                        raise ValueError("重新导入须包含已安装图集，以保持统一变换：" + "、".join(missing_previous))
                metadata = (art.parent / "data/config/stage3a-animation.json"
                            if args.output.resolve() == (art / "pixel").resolve()
                            else args.output / "stage3a-animation.json")
                base = json.loads((art.parent / "data/config/stage3a-animation.json").read_text(encoding="utf8"))
                for key in ("palms_atlas_px", "actor_scale_from_256", "reference_received"):
                    base.pop(key, None)
                base.update(config)
                count = sum(1 for _ in staged.rglob("*.png"))
                install(staged, args.output)
                metadata.write_text(json.dumps(base, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
            elif args.stage3b or args.check_stage3b:
                config_path = art.parent / "data/config/stage3b-animation.json"
                config = json.loads(config_path.read_text(encoding="utf8"))
                previews = root / "previews" if args.anchor_previews is not None else None
                manifest, missing = stage3b(source, staged / "stage3b", config, previews)
                count = sum(1 for _ in staged.rglob("*.png"))
                if missing:
                    print("Stage 3B 本次输入缺项：\n" + "\n".join(missing))
                if args.check_stage3b:
                    print(f"已检查 {count} 张 Stage 3B 图集")
                    return 2 if missing else 0
                if count or manifest["anchors"]:
                    install_stage3b(staged / "stage3b", args.output / "stage3b", manifest, config)
                if previews is not None and previews.exists():
                    args.anchor_previews.mkdir(parents=True, exist_ok=True)
                    for preview in previews.iterdir():
                        copy2(preview, args.anchor_previews / preview.name)
            else:
                only_stage2 = args.stage2 or args.stage2_complete
                is_stage2 = only_stage2 or any(p.name.upper().startswith("S2_") for p in source.rglob("*.png"))
                if not is_stage2 or (not only_stage2 and any(source.rglob("01*.png"))):
                    stage1(source, staged)
                    fallback_pack(art, staged)
                if is_stage2:
                    stage2(source, staged, args.stage2_complete)
                count = sum(1 for _ in staged.rglob("*.png"))
                install(staged, args.output)
    except (OSError, ValueError, BadZipFile, KeyError, AttributeError, TypeError, UnidentifiedImageError) as error:
        parser.exit(3 if check_only or args.stage3b or args.stage3c or args.stage4 or args.stage4b else 2, f"导入失败：{error}\n")
    print(f"已导入 {count} 张像素图集与部件：{args.output}")


if __name__ == "__main__":
    raise SystemExit(main())

