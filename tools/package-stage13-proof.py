"""Build the Stage 13 visual proofs and mix the PCM selected by the live game."""

import argparse
import json
import math
import struct
import subprocess
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont


def decode_qoa(raw):
    # QOA reference format: https://github.com/phoboslab/qoa
    magic, total = struct.unpack_from(">4sI", raw)
    if magic != b"qoaf":
        raise ValueError("Invalid QOA signature")
    offset = 8
    frames = []
    while offset < len(raw):
        config, count, size = struct.unpack_from(">IHH", raw, offset)
        channels, rate = config >> 24, config & 0xFFFFFF
        cursor = offset + 8
        states = []
        for _ in range(channels):
            state = struct.unpack_from(">8h", raw, cursor)
            states.append((list(state[:4]), list(state[4:])))
            cursor += 16
        block = np.empty((count, channels), dtype=np.int16)
        for start in range(0, count, 20):
            for channel, (history, weights) in enumerate(states):
                word, = struct.unpack_from(">Q", raw, cursor)
                cursor += 8
                scale = int((1 + (word >> 60)) ** 2.75 + .5)
                for i in range(min(20, count - start)):
                    value = (word >> (57 - 3 * i)) & 7
                    residual = int(scale * (.75, 2.5, 4.5, 7)[value // 2] + .5)
                    if value % 2:
                        residual = -residual
                    prediction = sum(h * w for h, w in zip(history, weights)) >> 13
                    sample = min(32767, max(-32768, prediction + residual))
                    for index, item in enumerate(history):
                        weights[index] += -(residual >> 4) if item < 0 else residual >> 4
                    history[:] = history[1:] + [sample]
                    block[start + i, channel] = sample
        if cursor != offset + size:
            raise ValueError("Invalid QOA frame extent")
        frames.append(block)
        offset += size
    result = np.concatenate(frames).astype(np.float32) / 32768
    if len(result) != total:
        raise ValueError("QOA frame count mismatch")
    return result, rate


def pcm(path, ffmpeg):
    if path.suffix == ".qoa":
        return decode_qoa(path.read_bytes())
    data = subprocess.check_output(
        [ffmpeg, "-v", "error", "-i", str(path), "-f", "f32le", "-ar", "48000", "-ac", "2", "-"]
    )
    return np.frombuffer(data, dtype="<f4").reshape(-1, 2), 48000


def mix_events(source, capture, ffmpeg, output):
    sample_rate = 48000
    mixed = np.zeros((capture["frames"] * 800, 2), dtype=np.float32)
    waves = {}
    for event in capture["samples"]:
        file = event["file"]
        if file not in waves:
            waves[file] = pcm(source / file, ffmpeg)
        samples, rate = waves[file]
        positions = np.arange(0, len(samples), rate * event["pitch"] / sample_rate)
        interpolated = np.column_stack([
            np.interp(positions, np.arange(len(samples)), samples[:, channel])
            for channel in range(samples.shape[1])
        ])
        start = event["frame"] * 800
        count = min(len(interpolated), len(mixed) - start)
        if count > 0:
            mixed[start:start + count] += interpolated[:count] * 10 ** (event["gain_db"] / 20)
    peak = np.max(np.abs(mixed))
    if peak < .01:
        raise ValueError("Combat mix is silent")
    mixed *= min(1.0, .89 / peak)
    with wave.open(str(output), "wb") as wav:
        wav.setparams((2, 2, sample_rate, 0, "NONE", "not compressed"))
        wav.writeframes((mixed * 32767).astype("<i2").tobytes())


BACKGROUND = "#10151b"
TITLE = "#e2dece"
SECONDARY = "#a5d9eb"


def font(size):
    return ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", size)


def sheet(source, out, title, files, cols, width=480):
    height = width * 9 // 16
    gutter, top = 8, 58
    rows = math.ceil(len(files) / cols)
    final = Image.new("RGB", (cols * (width + gutter) + gutter, top + rows * (height + 32 + gutter)), BACKGROUND)
    draw = ImageDraw.Draw(final)
    draw.text((12, 10), title, font=font(26), fill=TITLE)
    for index, (name, caption) in enumerate(files):
        tile = Image.open(source / (name + ".png")).convert("RGB")
        if tile.size != (1280, 720):
            raise ValueError((name, tile.size))
        x, y = gutter + index % cols * (width + gutter), top + index // cols * (height + 32 + gutter)
        final.paste(tile.resize((width, height), Image.Resampling.NEAREST), (x, y))
        draw.text((x + 3, y + height + 3), caption, font=font(17), fill=SECONDARY)
    final.save(out)


def spectrum(source, ffmpeg):
    samples = sorted(source.glob("spectrum_ice_*.wav"))
    samples += [source / "spectrum_stage12_ice_beam.wav", source / "spectrum_heavy_hit.wav"]
    image = Image.new("RGB", (1472, 720), BACKGROUND)
    draw = ImageDraw.Draw(image)
    draw.text((12, 10), "Stage 13 四层冰剑 PCM  /  Stage 12 原始冰束与 heavy_hit", fill=TITLE, font=font(25))
    colors = ("#183047", "#255471", "#468daf", "#a9d9e8", "#fdf6d6")
    for i, file in enumerate(samples):
        data, rate = pcm(file, ffmpeg)
        mono = data.mean(axis=1)
        x, y = 10 + (i % 4) * 366, 56 + (i // 4) * 161
        draw.text((x, y), file.stem.removeprefix("spectrum_"), fill=SECONDARY, font=font(17))
        starts = np.arange(0, max(1, len(mono) - 1024), 128)
        segments = np.array([mono[s:s + 1024] for s in starts]) * np.hanning(1024)
        bins = np.abs(np.fft.rfft(segments, axis=1)).T
        frequencies = np.geomspace(47, 10000, 106)
        rows = bins[np.round(frequencies * 1024 / rate).astype(int)]
        levels = np.clip((20 * np.log10(np.maximum(rows / 512, 1e-5)) + 70) / 14, 0, 4).astype(int)
        for t in range(levels.shape[1]):
            px = x + math.floor(t * 346 / levels.shape[1])
            px_end = x + math.floor((t + 1) * 346 / levels.shape[1])
            for band in range(106):
                draw.line((px, y + 127 - band, px_end, y + 127 - band), fill=colors[levels[band, t]])
        draw.text((x, y + 130), f"47 Hz–10 kHz · {len(mono) / rate:.2f} s", fill=SECONDARY, font=font(13))
    return image


def build_sheets(source, output, ffmpeg):
    run = [(f"run{form}_{tick:02d}", f"{name} · tick {tick}")
           for form, name in enumerate(("白凝冰", "赤角龙人 · 白相")) for tick in range(12, 46, 3)]
    sheet(source, output / "01_bnb_and_bnb2_smooth_run_consecutive_frames.png", "白凝冰双形态 · 每隔 3 tick 实机连拍", run, 6, 352)
    guard = [(f"guard_{key}_{tick:03d}", f"{name} · S 持续按住 · tick {tick}")
             for key, name in (("bnb", "白凝冰"), ("fy", "方源"), ("lg", "龙公"))
             for tick in (4, 16, 48, 96, 144, 192)]
    sheet(source, output / "02_guard_hold_3sec_locked_and_fy_blood_ink_shield.png", "三角色格挡 · 架盾与持续定格", guard, 6, 352)
    ranged = [(f"combo0_j{i}", f"220 px · J{i}") for i in range(1, 7)]
    ranged += [(f"{move}_{tick:03d}", f"{name} · tick {tick}")
               for move, name, ticks in (("ice_fan", "KJ 冰雨", [9, 17, 24]), ("storm", "冰刃风暴", [18, 32, 50]),
                                         ("coffin", "蓝鸟冰棺", [18, 31, 46, 62, 84, 107]))
               for tick in ticks]
    sheet(source, output / "03_bnb_stage1_ranged_ice_combo_j1_to_j6_and_vfx.png", "北冥冰魄 · 御冰六连与技能", ranged, 4)
    melee = [("bnb2_awakening", "J+K · 赤角龙人觉醒")] + [(f"combo1_j{i}", f"白相重剑 · J{i}") for i in range(1, 7)]
    melee += [(f"baixiang_{tick:03d}", f"白相奥义 · tick {tick}") for tick in (18, 43, 61, 85)]
    melee += [("fy_300_hud", "方源满 300 气")] + [(f"cicada_{tick:03d}", f"春秋蝉 · tick {tick}") for tick in (10, 20, 30, 45, 60, 80)]
    sheet(source, output / "04_bnb2_melee_heavy_sword_and_fy_cicada_rebirth.png", "白相重剑 · 方源春秋蝉", melee, 4)
    settings = output / "05_bvn_qi_settings_500hp_and_audio_spectrum.png"
    hp = [(f"hp_{value}", f"{value}%") for value in (100, 200, 300, 500)]
    hp.append(("hp_5000_qi_0", "5000/5000 HP · 初始气 0"))
    sheet(source, settings, "对局血量 · 四档设定与初始 HUD", hp, 3)
    upper = Image.open(settings).convert("RGB")
    lower = spectrum(source, ffmpeg)
    combined = Image.new("RGB", (max(upper.width, lower.width), upper.height + lower.height), BACKGROUND)
    combined.paste(upper, (0, 0))
    combined.paste(lower, (0, upper.height))
    combined.save(settings)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stills", type=Path)
    parser.add_argument("frames", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    capture = json.loads((args.stills / "capture.json").read_text(encoding="utf-8"))
    if capture["errors"] or len(list(args.frames.glob("f_*.jpg"))) != capture["frames"]:
        raise ValueError(f"Incomplete OpenGL capture: {capture['errors']}")
    build_sheets(args.stills, args.output, args.ffmpeg)
    audio = args.stills / "combat_mix.wav"
    mix_events(args.stills, capture, args.ffmpeg, audio)
    movie = args.output / "stage13_showcase_with_audio_60fps.mp4"
    subprocess.run([args.ffmpeg, "-v", "error", "-y", "-framerate", "60", "-i", str(args.frames / "f_%05d.jpg"),
                    "-i", str(audio), "-c:v", "libx264", "-preset", "fast", "-crf", "17", "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-movflags", "+faststart", "-shortest", str(movie)],
                   check=True)


if __name__ == "__main__":
    main()
