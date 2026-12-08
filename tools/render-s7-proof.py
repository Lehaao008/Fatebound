"""Assemble full-frame S7 captures and transcode the Godot Movie Maker recording."""

import argparse
import hashlib
import json
import math
import subprocess
from pathlib import Path

import imageio_ffmpeg
from PIL import Image, ImageDraw, ImageFont


GROUPS = {
    "run_garments_strip": ("Sprint cycle / five forms", 4, 20),
    "jump_air_hit_scale_strip": ("Standing, jump, airborne, hitstun, launch and Skill2 (W+J) / FY & LG", 3, 12),
    "normal_6hit_contact_strip": ("Six clean contacts / Fang Yuan and Duke Long", 3, 12),
    "camera_near_far_stage_strip": ("Camera travel / near, wide and near again", 3, 5),
    "shunpo_vanish_and_air_chase_strip": ("Shunpo ground, close cross-up auto-turn and real launch air chase", 3, 12),
}


def make_strip(raw, output, name, frames):
    title, columns, count = GROUPS[name]
    if len(frames) != count:
        raise ValueError(f"{name}: expected {count} rendered frames, saw {len(frames)}")
    width, height = 1120, 840
    pad, header, caption = 22, 78, 45
    rows = math.ceil(count / columns)
    sheet = Image.new("RGB", (columns * (width + pad) + pad, rows * (height + caption + pad) + header), "#11191D")
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.load_default(size=33)
    label_font = ImageFont.load_default(size=23)
    draw.text((pad, 23), title, fill="#F5F5EB", font=title_font)
    for index, frame in enumerate(frames):
        row, col = divmod(index, columns)
        x, y = pad + col * (width + pad), header + row * (height + caption + pad)
        with Image.open(raw / frame["file"]) as image:
            if image.size != (frame["width"], frame["height"]) or min(image.size) < 900:
                raise ValueError(f"Unexpected capture dimensions in {frame['file']}: {image.size}")
            sheet.paste(image.resize((width, height), Image.Resampling.LANCZOS), (x, y + caption))
        draw.text((x, y + 7), frame["label"], fill="#F5F5EB", font=label_font)
        draw.text((x + width, y + 7), f"tick {frame['tick']:04d}", anchor="ra", fill="#B9C9CD", font=label_font)
    sheet.save(output / f"{name}.png", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--pck", type=Path, required=True)
    args = parser.parse_args()
    trace = json.loads((args.capture / "frames.json").read_text(encoding="utf-8"))
    if trace["errors"]:
        raise ValueError("; ".join(trace["errors"]))
    args.output.mkdir(parents=True, exist_ok=True)
    for name in GROUPS:
        frames = [frame for frame in trace["frames"] if frame["group"] == name]
        make_strip(args.capture, args.output, name, frames)
    video = args.output / "s7_live_showcase.mp4"
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", str(args.capture / "showcase.avi"),
                    "-c:v", "libx264", "-crf", "17", "-preset", "medium", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", str(video)], check=True)
    subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-xerror", "-i", str(video),
                    "-f", "null", "-"], check=True)
    with args.pck.open("rb") as pack:
        trace["pck_sha256"] = hashlib.file_digest(pack, "sha256").hexdigest().upper()
    (args.output / "frames.json").write_text(json.dumps(trace, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
