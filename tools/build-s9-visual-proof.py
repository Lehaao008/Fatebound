#!/usr/bin/env python3
"""Compose the 5 required 1600x1200 Stage 9 OpenGL visual proof sheets and encode 60fps MP4 showcase."""

import argparse
import json
import subprocess
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import imageio_ffmpeg

W, H = 1600, 1200
BG = (11, 13, 16)
PANEL_BORDER = (216, 169, 75)
HEADER_BG = (18, 24, 27)
LABEL_BG = (14, 19, 22)
TEXT_GOLD = (244, 212, 132)
TEXT_LIGHT = (237, 227, 206)
TEXT_SUB = (171, 162, 143)
ACCENT_RED = (201, 59, 43)


def load_fonts(root: Path):
    pixel_ttf = root / "assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf"
    title_ttf = root / "assets/fonts/MaShanZheng-Regular.ttf"
    f_title = ImageFont.truetype(str(title_ttf), 34) if title_ttf.is_file() else ImageFont.load_default()
    f_sub = ImageFont.truetype(str(pixel_ttf), 16) if pixel_ttf.is_file() else ImageFont.load_default()
    f_cap = ImageFont.truetype(str(pixel_ttf), 15) if pixel_ttf.is_file() else ImageFont.load_default()
    f_cap_sm = ImageFont.truetype(str(pixel_ttf), 13) if pixel_ttf.is_file() else ImageFont.load_default()
    return f_title, f_sub, f_cap, f_cap_sm


def make_header(canvas: Image.Image, draw: ImageDraw.ImageDraw, title: str, subtitle: str, f_title, f_sub):
    draw.rectangle([0, 0, W, 76], fill=HEADER_BG)
    draw.rectangle([0, 74, W, 76], fill=PANEL_BORDER)
    draw.text((24, 10), title, font=f_title, fill=TEXT_GOLD)
    draw.text((26, 50), subtitle, font=f_sub, fill=TEXT_SUB)


def wrap_text(draw: ImageDraw.ImageDraw, text: str, font, max_w: int) -> list[str]:
    lines = []
    cur = ""
    for ch in text:
        cand = cur + ch
        bb = draw.textbbox((0, 0), cand, font=font)
        if bb[2] - bb[0] > max_w and cur:
            lines.append(cur)
            cur = ch
        else:
            cur = cand
    if cur:
        lines.append(cur)
    return lines[:2]


def paste_panel(canvas: Image.Image, draw: ImageDraw.ImageDraw, img: Image.Image, box, caption: str, f_cap, badge: str = "", cap_h: int = 30):
    x0, y0, x1, y1 = box
    img_h = (y1 - y0) - cap_h - 4
    img_w = (x1 - x0) - 4
    draw.rectangle([x0, y0, x1, y1], fill=LABEL_BG, outline=PANEL_BORDER, width=2)
    src_w, src_h = img.size
    scale = min(img_w / src_w, img_h / src_h)
    nw, nh = max(1, int(round(src_w * scale))), max(1, int(round(src_h * scale)))
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    px = x0 + 2 + (img_w - nw) // 2
    py = y0 + 2 + (img_h - nh) // 2
    canvas.paste(resized, (px, py))
    cy0 = y1 - cap_h - 1
    draw.rectangle([x0 + 2, cy0, x1 - 2, y1 - 2], fill=LABEL_BG)
    draw.line([x0 + 2, cy0, x1 - 2, cy0], fill=(80, 68, 42), width=1)
    text_x = x0 + 10
    if badge:
        bw = 46
        draw.rectangle([x0 + 6, cy0 + 5, x0 + 6 + bw, cy0 + 25], fill=ACCENT_RED)
        bb = draw.textbbox((0, 0), badge, font=f_cap)
        tw = bb[2] - bb[0]
        draw.text((x0 + 6 + max(2, (bw - tw) // 2), cy0 + 7), badge, font=f_cap, fill=TEXT_LIGHT)
        text_x = x0 + 58
    max_tw = (x1 - 6) - text_x
    lines = wrap_text(draw, caption, f_cap, max_tw)
    for li, ln in enumerate(lines):
        draw.text((text_x, cy0 + 6 + li * 18), ln, font=f_cap, fill=TEXT_LIGHT)


def compose_2x2(raw_dir: Path, out_path: Path, title: str, subtitle: str, panels, fonts):
    f_title, f_sub, f_cap, _ = fonts
    canvas = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(canvas)
    make_header(canvas, draw, title, subtitle, f_title, f_sub)
    margin = 16
    gap = 14
    top = 90
    cw = (W - margin * 2 - gap) // 2
    ch = (H - top - margin - gap) // 2
    for idx, (img_or_name, cap, badge) in enumerate(panels):
        r, c = divmod(idx, 2)
        x0 = margin + c * (cw + gap)
        y0 = top + r * (ch + gap)
        img = img_or_name if isinstance(img_or_name, Image.Image) else Image.open(raw_dir / img_or_name).convert("RGB")
        paste_panel(canvas, draw, img, (x0, y0, x0 + cw, y0 + ch), cap, f_cap, badge)
    canvas.save(out_path, "PNG")
    print(f"COMPOSED {out_path} ({canvas.size[0]}x{canvas.size[1]})")


def compose_4x2(raw_dir: Path, out_path: Path, title: str, subtitle: str, panels, fonts):
    f_title, f_sub, _, f_cap_sm = fonts
    canvas = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(canvas)
    make_header(canvas, draw, title, subtitle, f_title, f_sub)
    margin = 14
    gap = 10
    top = 90
    cw = (W - margin * 2 - gap * 3) // 4
    ch = (H - top - margin - gap) // 2
    for idx, (fname, cap, badge) in enumerate(panels):
        r, c = divmod(idx, 4)
        x0 = margin + c * (cw + gap)
        y0 = top + r * (ch + gap)
        img = Image.open(raw_dir / fname).convert("RGB")
        paste_panel(canvas, draw, img, (x0, y0, x0 + cw, y0 + ch), cap, f_cap_sm, badge, cap_h=46)
    canvas.save(out_path, "PNG")
    print(f"COMPOSED {out_path} ({canvas.size[0]}x{canvas.size[1]})")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--raw-dir", type=Path, required=True)
    parser.add_argument("--out-dir", type=Path, required=True)
    parser.add_argument("--video-frames-dir", type=Path)
    args = parser.parse_args()

    args.out_dir.mkdir(parents=True, exist_ok=True)
    fonts = load_fonts(args.root)
    meta_path = args.raw_dir / "capture_meta.json"
    label_map = {}
    if meta_path.is_file():
        m = json.loads(meta_path.read_text(encoding="utf-8"))
        for row in m.get("frames", []):
            label_map[row["file"]] = row["label"]

    def lbl(fname, fallback):
        return label_map.get(fname, fallback)

    # 01: Title + Select (2x2 with 1:1 native pixel zoom crop in 4th quadrant)
    title_img = Image.open(args.raw_dir / "s01_01_title.png").convert("RGB")
    # Native 1:1 crisp crop showing full title calligraphy + cinnabar seal + menu rivets
    crop_box = (40, 40, 1160, 880)
    zoom_crop = title_img.crop(crop_box)
    compose_2x2(
        args.raw_dir,
        args.out_dir / "01_pixel_ui_title_and_select.png",
        "Stage 9 像素仙侠新UI：主标题页与选人盘",
        "Fusion Pixel 12px 开源像素字体 + MaShanZheng 东方书法 + 像素雕刻暗金回纹 / 古铜铆钉 / 斑驳朱砂印 (OpenGL 1600x1200)",
        [
            ("s01_01_title.png", "主标题页（暗金玄玉像素石刻 + 书法主标）", "01"),
            ("s01_02_select_2char.png", "正式双璧选人盘（方源 × 龙公）", "02"),
            ("s01_03_select_6char.png", "多列像素印谱扩展选人盘（6角色动态排版）", "03"),
            (zoom_crop, "局部高清特写（书法字形、朱砂印与像素铆钉零模糊）", "ZOOM"),
        ],
        fonts,
    )

    # 02: Settings, Pause Movelist, HUD (7px Guard Gauge), Result Plaque (2x2)
    compose_2x2(
        args.raw_dir,
        args.out_dir / "02_pixel_ui_settings_pause_hud_result.png",
        "Stage 9 全界面像素重铸：设置、暂停出招表、战斗HUD与结算碑文",
        "天工设置中心 + 暂停分类出招表 + 7px 十晶格护体格挡槽与三段爆闪气槽 + 胜负朱砂碑文 (OpenGL 1600x1200)",
        [
            ("s02_01_settings.png", "天工设置中心（像素石刻四页签 + 双设备键帽）", "SET"),
            ("s02_02_pause.png", "暂停分类出招表（背景冻结 + 像素石刻分类）", "MOV"),
            ("s02_03_hud.png", "战斗 HUD（7px十晶格护体格挡槽 + 残血尾迹 + 气槽）", "HUD"),
            ("s02_04_result.png", "胜负碑文结算页（朱砂胜印 + 四维战绩表）", "WIN"),
        ],
        fonts,
    )

    # 03: 8-Panel S-Guard vs Sword Tsunami Zero Passthrough + Guard Crush
    compose_4x2(
        args.raw_dir,
        args.out_dir / "03_guard_sword_tsunami_zero_passthrough_strip.png",
        "Stage 9 S键实防「剑浪三叠」零穿透零掉血与破防爆碎 8格连拍",
        "六边形玄玉金罡护盾实时显色变色 | 剑浪撞盾即爆碎 (0穿透) | 龙公HP严格100%零削血 | 满压耗尽触发玻璃炸裂与【破防】朱砂印",
        [
            ("s03_01_guard_wave_approach.png", lbl("s03_01_guard_wave_approach.png", "剑浪起手 架起六边形护盾"), "F1"),
            ("s03_02_guard_wave_hit1.png", lbl("s03_02_guard_wave_hit1.png", "浪1撞盾爆碎 0穿透"), "F2"),
            ("s03_05_zero_passthrough_mid.png", lbl("s03_05_zero_passthrough_mid.png", "浪1后3帧 身后0穿透"), "F3"),
            ("s03_03_guard_wave_hit2.png", lbl("s03_03_guard_wave_hit2.png", "浪2撞盾爆碎 护盾扣减"), "F4"),
            ("s03_04_guard_wave_hit3.png", lbl("s03_04_guard_wave_hit3.png", "浪3撞盾爆碎 0削血"), "F5"),
            ("s03_06_aftermath_zero_hp_loss.png", lbl("s03_06_aftermath_zero_hp_loss.png", "三叠完防 HP严格100%"), "F6"),
            ("s03_07_guard_critical_cracks.png", lbl("s03_07_guard_critical_cracks.png", "残盾朱砂裂纹警示"), "F7"),
            ("s03_08_guard_crush_shatter.png", lbl("s03_08_guard_crush_shatter.png", "破防玻璃炸裂+【破防】印"), "F8"),
        ],
        fonts,
    )

    # 04: 8-Panel 1/60s Fluid Sword Wave + Unsealed Combo Slashes
    compose_4x2(
        args.raw_dir,
        args.out_dir / "04_sword_tsunami_and_combo_slashes_60fps_strip.png",
        "Stage 9 60fps 流体「剑浪三叠」逐帧连拍与全形态普攻刀光解封",
        "上排：相邻 1/60s 4帧连续丝滑推进（4层流体主浪刃+丝带拖尾+犁地水雾）；下排：fy/lg/lg2/lg3 双层 BLEND_MODE_ADD 刀罡与残影",
        [
            ("s04_01_sword_wave_60fps_f1.png", lbl("s04_01_sword_wave_60fps_f1.png", "剑浪 1/60s #1"), "1/60"),
            ("s04_02_sword_wave_60fps_f2.png", lbl("s04_02_sword_wave_60fps_f2.png", "剑浪 1/60s #2"), "2/60"),
            ("s04_03_sword_wave_60fps_f3.png", lbl("s04_03_sword_wave_60fps_f3.png", "剑浪 1/60s #3"), "3/60"),
            ("s04_04_sword_wave_60fps_f4.png", lbl("s04_04_sword_wave_60fps_f4.png", "剑浪 1/60s #4"), "4/60"),
            ("s04_05_slash_fy_j6.png", "方源 砍6 双层ADD冰青刀罡弧与定向气锥", "FY"),
            ("s04_06_slash_lg_j5.png", "龙公1阶 砍5 紫金拳罡与动态残影", "LG1"),
            ("s04_07_slash_lg2_j6.png", "龙公2阶 砍6 1.26x扩展鎏金斩弧", "LG2"),
            ("s04_08_slash_lg3_j6.png", "龙公3阶 砍6 1.48x巨幅觉醒金罡斩", "LG3"),
        ],
        fonts,
    )

    # 05: Heavy Hitfeel + LG Phase Reach Proof + Qi Economy +117 Proof
    compose_4x2(
        args.raw_dir,
        args.out_dir / "05_heavy_hitfeel_and_lg_phase_reach_strip.png",
        "Stage 9 重打击感白闪震屏、龙公变身射程与六连+117气实证",
        "受击硬白闪 + 地震震屏 + 龙公 lg(100px) -> lg2(+26%) -> lg3(+48%) 同距挥空/命中对比 + 六连气槽飙升 +117 气实证",
        [
            ("s05_01_heavy_white_flash.png", lbl("s05_01_heavy_white_flash.png", "砍6重打击硬白闪+震屏"), "HIT"),
            ("s05_02_seismic_super_slam.png", lbl("s05_02_seismic_super_slam.png", "超必杀地震重砸"), "SLAM"),
            ("s05_03_reach_lg_d112_whiff.png", lbl("s05_03_reach_lg_d112_whiff.png", "112px lg 挥空"), "LG1"),
            ("s05_04_reach_lg2_d112_hit.png", lbl("s05_04_reach_lg2_d112_hit.png", "112px lg2 命中!"), "LG2"),
            ("s05_05_reach_lg2_d132_whiff.png", lbl("s05_05_reach_lg2_d132_whiff.png", "132px lg2 挥空"), "LG2"),
            ("s05_06_reach_lg3_d132_hit.png", lbl("s05_06_reach_lg3_d132_hit.png", "132px lg3 命中!"), "LG3"),
            ("s05_07_qi_before_6hit.png", lbl("s05_07_qi_before_6hit.png", "六连前 气=000"), "QI 0"),
            ("s05_08_qi_after_6hit.png", lbl("s05_08_qi_after_6hit.png", "六连后 气=+118"), "+118"),
        ],
        fonts,
    )

    # Encode 60fps MP4 showcase if video frames exist
    if args.video_frames_dir and args.video_frames_dir.is_dir():
        frames = sorted(args.video_frames_dir.glob("f_*.jpg"))
        if frames:
            ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
            mp4_path = args.out_dir / "s9_live_60fps_showcase.mp4"
            cmd = [
                ffmpeg, "-y",
                "-framerate", "60",
                "-i", str(args.video_frames_dir / "f_%05d.jpg"),
                "-c:v", "libx264",
                "-pix_fmt", "yuv420p",
                "-crf", "19",
                "-preset", "medium",
                "-movflags", "+faststart",
                str(mp4_path),
            ]
            res = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
            if res.returncode != 0:
                print("FFMPEG ERROR:", res.stderr[-1000:], file=sys.stderr)
                sys.exit(1)
            print(f"ENCODED {mp4_path} ({len(frames)} frames @ 60fps = {len(frames)/60.0:.2f}s, {mp4_path.stat().st_size} bytes)")
        else:
            print("WARNING: No video frames found in", args.video_frames_dir, file=sys.stderr)
            sys.exit(1)


if __name__ == "__main__":
    main()
