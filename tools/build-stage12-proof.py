"""Assemble the native GL evidence panels and encode one frame per 60 Hz tick."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
FONT = ROOT / "assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf"

PANELS = {
    "01_select_24slot_bnb_and_jk_hud": [
        ("select", "24 槽选人 · 白凝冰双形态"),
        ("hud", "满三格气 · 1P J+K / 2P 1+2"),
        ("pause", "暂停出招表"),
    ],
    "02_bnb_stage1_combo_and_ice_skills_strip": [
        *[(f"form1_j{i}", f"一阶 J{i}") for i in range(1, 7)],
        ("form1_skill1", "冰锥齐射"),
        ("form1_skill2", "冰刃风暴"),
        ("form1_skill3", "蓝鸟冰棺 · 特写"),
        ("bnb_frozen", "蓝鸟冰棺 · 封冻"),
        ("bnb_shatter", "极寒冰爆 · 碎冰"),
        ("bnb_guard", "北冥玄冰棱晶盾"),
    ],
    "03_jk_transform_bnb2_and_dukelong_lg2_lg3_strip": [
        ("bnb2_awakening_cutin", "J+K · 白相觉醒"),
        ("lg2_awakening_cutin", "J+K · 孽龙狂化"),
        ("lg3_sanqi", "濒死触发 · 三气归来"),
        ("bnb2_awakening", "赤角龙人 · 白相"),
        ("lg2_awakening", "孽龙冲天气柱 · 紫电与震波"),
    ],
    "04_bnb2_distinct_combo_and_baixiang_skills_strip": [
        *[(f"form2_j{i}", f"二阶 J{i}") for i in range(1, 7)],
        ("form2_skill1", "白相仙蛇迷津雾"),
        ("form2_skill2", "冷眼 · 极寒洞穿"),
        ("form2_skill3", "冰魄仙剑纵横"),
        ("form2_ultimate_cutin", "仙道杀招 · 白相特写"),
        ("form2_skill4", "仙道杀招 · 白相"),
        ("form2_skill5", "人人如龙 · 寒狱崩"),
    ],
    "05_unified_stages_all_fighters_comparison": [
        ("wangting_all_fighters", "王庭 · 方源／白凝冰／白相／龙公"),
        ("tianting_all_fighters", "天庭 · 方源／白凝冰／白相／龙公"),
        ("zhenyang_feige_all_fighters", "八十八角真阳楼飞阁 · 白相踩二层平台"),
    ],
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def make_panel(name, frames, source, destination):
    columns, width, height, caption = 3, 1280, 720, 36
    rows = (len(frames) + columns - 1) // columns
    out = Image.new("RGB", (width * columns, (height + caption) * rows), "#151920")
    draw = ImageDraw.Draw(out)
    font = ImageFont.truetype(str(FONT), 24)
    records = []
    for index, (key, label) in enumerate(frames):
        path = source / (key + ".png")
        with Image.open(path) as frame:
            if frame.size != (width, height):
                raise ValueError(f"{path}: unexpected viewport size {frame.size}")
            x, y = index % columns * width, index // columns * (height + caption)
            out.paste(frame.convert("RGB"), (x, y + caption))
            draw.text((x + 12, y + 4), label, font=font, fill="#e4d3a8")
        records.append(dict(frame=path.name, sha256=digest(path)))
    path = destination / (name + ".png")
    out.save(path, optimize=True)
    return dict(sha256=digest(path), frames=records)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stills", type=Path)
    parser.add_argument("frames", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    args.destination.mkdir(parents=True, exist_ok=True)
    index = {name: make_panel(name, frames, args.stills, args.destination) for name, frames in PANELS.items()}
    frames = sorted(args.frames.glob("f_*.jpg"))
    if not 1080 <= len(frames) <= 1440 or any(f.name != f"f_{i:05}.jpg" for i, f in enumerate(frames)):
        raise ValueError("Expected 18–24 seconds of contiguous native 60 Hz capture frames.")
    from imageio_ffmpeg import get_ffmpeg_exe
    target = args.destination / "stage12_showcase_60fps.mp4"
    subprocess.run([
        get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-y", "-framerate", "60",
        "-i", str(args.frames / "f_%05d.jpg"), "-frames:v", str(len(frames)),
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17", "-movflags", "+faststart", str(target),
    ], check=True)
    index[target.name] = dict(sha256=digest(target), width=1280, height=720, fps=60, frames=len(frames),
                              duration_seconds=len(frames) / 60)
    metadata = args.destination / "frames.json"
    metadata.write_text(json.dumps(index, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
