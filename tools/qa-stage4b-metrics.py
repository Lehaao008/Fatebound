"""Measure Stage 4B gameplay captures and Stage 4 effects masks. Requires Pillow and NumPy."""
import argparse
import csv
import json
from itertools import groupby
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont


BAND = (0, 94, 800, 550)
STAGE5B_EFFECTS = {"fy-SI-hit", "fy-SI-miss", "fy-SI-guard", "fy2-SI-hit",
                   "lg-WI-hit", "lg-SI-hit", "lg3-SI-hit", "lg-I-hit", "fy-WI-hit"}
VERTICAL_EFFECTS = {"lg-SI-hit", "lg-I-hit", "fy-WI-hit"}


def csv_in(path):
    with path.open(encoding="utf-8", newline="") as stream:
        return list(csv.DictReader(stream))


def csv_out(path, rows):
    if not rows:
        return
    with path.open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def connected_measure(mask, vertical_main):
    """Use four-connected pixel runs; thickness is along the short axis."""
    if not vertical_main:
        mask = mask.T
    spans = []
    previous = []
    parent = []
    extent = []

    def root(index):
        while parent[index] != index:
            parent[index] = parent[parent[index]]
            index = parent[index]
        return index

    changes = np.diff(np.pad(mask, ((0, 0), (1, 1))), axis=1)
    rows, cols = np.nonzero(changes)
    for y, points in groupby(zip(rows.tolist(), cols.tolist()), key=lambda point: point[0]):
        xs = [x for _, x in points]
        if not previous or y != previous[0][0] + 1:
            previous = []
        span_row = []
        pos = 0
        for x0, x1 in zip(xs[0::2], xs[1::2]):
            index = len(parent)
            parent.append(index)
            extent.append([x1-x0, x0, y, x1, y+1, x1-x0])
            spans.append(index)
            span_row.append((y, x0, x1, index))
            while pos < len(previous) and previous[pos][2] <= x0:
                pos += 1
            pos2 = pos
            while pos2 < len(previous) and previous[pos2][1] < x1:
                a, b = root(index), root(previous[pos2][3])
                if a != b:
                    if extent[a][0] > extent[b][0]:
                        a, b = b, a
                    parent[a] = b
                    ar, br = extent[a], extent[b]
                    extent[b] = [ar[0]+br[0], min(ar[1],br[1]), min(ar[2],br[2]),
                                 max(ar[3],br[3]), max(ar[4],br[4]), max(ar[5],br[5])]
                pos2 += 1
        previous = span_row
    if not spans:
        return 0, 0, 0, 0
    area,x,y,r,b,thick = max((extent[i] for i in spans if parent[i]==i), key=lambda item:item[0])
    return (area, b-y, r-x, thick) if not vertical_main else (area, r-x, b-y, thick)


def effect_statistics(folder, edition, chest, *, require_stage5b=False):
    reports = []
    paths = sorted(folder.glob("*-mask-*.png"))
    for case, images in groupby(paths, key=lambda p:p.stem.split("-mask-")[0]):
        current = []
        for file in images:
            image = Image.open(file).convert("RGB").crop(BAND)
            mask = np.asarray(image).max(axis=-1)>20
            yy, xx = np.nonzero(mask)
            box_w = int(xx.max()-xx.min()+1) if xx.size else 0
            box_h = int(yy.max()-yy.min()+1) if yy.size else 0
            area,w,h,thick = connected_measure(mask, case in VERTICAL_EFFECTS)
            current.append((int(file.stem.rsplit("-",1)[1]),box_w,box_h,int(xx.size),area,w,h,thick))
        peak = max(current,key=lambda v:v[4])
        visible_peak = max(current,key=lambda v:v[3])
        peak_thick = max(v[7] for v in current)
        interval = current[1][0]-current[0][0] if len(current)>1 else 1
        half=[peak[4]>0 and v[4]*2>=peak[4] for v in current]
        longest=max((len(list(seq)) for valid,seq in groupby(half) if valid), default=0)
        profile=case.split("-")[0]
        peak_scene=min(folder.glob(f"{case}-scene-*.png"),
                       key=lambda p:abs(int(p.stem.rsplit("-",1)[1])-peak[0]),default=None)
        reports.append(dict(edition=edition,case=case,samples=len(current),interval_60hz=interval,
            bbox_peak_width=max(v[1] for v in current),bbox_peak_height=max(v[2] for v in current),
            visible_peak_area_pct=round(visible_peak[3]/(800*456)*100,2),
            visible_peak_pixels=visible_peak[3], visible_peak_step=visible_peak[0],
            visible_peak_bbox_width=visible_peak[1], visible_peak_bbox_height=visible_peak[2],
            main_peak_area_pct=round(peak[4]/(800*456)*100,2), main_peak_step=peak[0],
            main_peak_width=peak[5],main_peak_height=peak[6], main_max_width=max(v[5] for v in current),
            main_max_height=max(v[6] for v in current), max_thickness=peak_thick,
            thickness_vs_marked_shoulders=round(peak_thick/chest[profile],2) if profile in chest else "",
            consecutive_half_peak_samples=longest, estimate_steps_at_half_peak=longest*interval,
            scene=peak_scene.name if peak_scene else ""))
    if require_stage5b:
        visible = {row["case"] for row in reports if row["visible_peak_pixels"] > 0}
        missing = STAGE5B_EFFECTS - visible
        if missing:
            raise ValueError("缺少有效特效抓图：" + "、".join(sorted(missing)))
    return reports


def frame_statistics(folder):
    transitions = []
    strikes = []
    for scenario in sorted(p for p in folder.iterdir() if p.is_dir() and (p/"display.jsonl").is_file()):
        all_rows = [json.loads(line) for line in (scenario/"display.jsonl").read_text(encoding="utf-8").splitlines()]
        subject = 2 if scenario.name.endswith("-mirror") else 1
        frames = [row for row in all_rows if row["type"]=="frame" and row["player"]==subject]
        contacts = [row for row in csv_in(scenario/"contact.csv") if int(row["player"])==subject]
        for previous, upcoming in zip(contacts,contacts[1:]):
            if int(upcoming["cast"]) != int(previous["cast"])+1:
                continue
            first,last=map(int,(previous["simulation"], upcoming["simulation"]))
            middle = [r for r in frames if first<r["simulation"]<last]
            by_pose = [(r["atlas"],r["cell"]) for r in middle]
            keys = list(dict.fromkeys(by_pose))
            links = [k for k in keys if k[0].startswith("stage4b/") and "-link" in k[0]]
            longest = max((len(list(seq)) for _,seq in groupby(by_pose)),default=0)
            transitions.append(dict(scenario=scenario.name,previous=previous["action"],next=upcoming["action"],
                previous_result=previous["result"],next_result=upcoming["result"],contact_gap_sim_steps=last-first,
                available_mid_steps=max(0,last-first-1),unique_mid_poses=len(keys),displayed_e_link_cells=len(links),
                e_cells=" ".join(str(k[1]) for k in links),longest_hold_display_steps=longest))
        for cast, seq in groupby(frames,key=lambda r:(r["cast"],r["action"])):
            rows=list(seq)
            if not cast[1].startswith("砍") or cast[1] not in [f"砍{i}" for i in range(1,6)]:
                continue
            poses=[(r["atlas"],r["cell"]) for r in rows]
            sequence=list(dict.fromkeys(poses))
            stages=[r for r in rows if r["hitstop"]>0]
            strikes.append(dict(scenario=scenario.name,cast=cast[0],action=cast[1],profile=rows[0]["profile"],
                accepted=rows[0]["accepted"],pressed=rows[0]["pressed"],atlas=sequence[0][0],
                unique_poses=len(sequence),cells=" ".join(f"{k.rsplit('/',1)[-1]}:{c}" for k,c in sequence),
                longest_hold_display_steps=max(len(list(seq)) for _,seq in groupby(poses)),
                hitstop_display_steps=len(stages),head_and_shoulders_marked_steps=sum("brow" in r["landmarks"] for r in rows)))
    return transitions,strikes


def calibration(folder):
    rows = [json.loads(line) for line in (folder/"scale.jsonl").read_text(encoding="utf-8").splitlines()]
    scales = []
    chest = {}
    for (stage,profile,camera), seq in groupby(rows,key=lambda r:(r["stage"],r["profile"],r["camera_preset"])):
        frames=list(seq)
        selected=[next(r for r in frames if r["display"]==step) for step in [3,6,12,15]]
        if "projection" in frames[0]:
            check_scale_samples(frames, profile, camera)
        for row in selected:
            reference=selected[2] if row["display"]==15 else selected[0]
            marks=row["landmarks"]
            vert=lambda a,b: round(abs(marks[a][1]-marks[b][1]),3) if a in marks and b in marks else ""
            chest_width=round(abs(marks["shoulder_front"][0]-marks["shoulder_back"][0]),3) if "shoulder_front" in marks and "shoulder_back" in marks else ""
            if row["display"]==3 and camera==1 and chest_width:
                chest[profile]=chest_width
            scales.append(dict(stage=stage,profile=profile,camera=camera,display_step=row["display"],pose=row["action"],atlas=row["atlas"],cell=row["cell"],
                world_per_atlas_px=round(row["scale"],4),zoom=round(row["zoom"],3),height_with_hair_horns=round(row["outline"],2),
                pct_canvas=round(row["pct_canvas"],2),pct_battle_band=round(row["pct_fight_band"],2),
                brow_to_chin=vert("brow","chin"),hip_to_front_shoulder=vert("hip","shoulder_front"),
                marked_shoulders=chest_width, head_width=round(abs(marks["temple_right"][0]-marks["temple_left"][0]),3)
                    if "temple_right" in marks and "temple_left" in marks else "",
                height_without_horn=vert("foot","crown"), foot_x=marks["foot"][0],foot_y=marks["foot"][1],
                foot_dx=round(marks["foot"][0]-reference["landmarks"]["foot"][0],2),
                foot_dy=round(marks["foot"][1]-reference["landmarks"]["foot"][1],2)))
    return scales,chest


def check_scale_samples(frames, profile, camera):
    standing = next(row for row in frames if row["display"] == 3)
    standing_ratio = standing["outline"] / standing["projection"] * 0.94 / 600
    if camera == 1 and not 0.185 <= standing_ratio <= 0.195:
        raise ValueError(f"{profile}: full standing silhouette outside 18.5%–19.5%")
    atlas_scales = {}
    for row in frames:
        registered = atlas_scales.setdefault(row["atlas"], row["scale"])
        if abs(row["scale"] - registered) > 1e-6:
            raise ValueError(f"{profile} {row['atlas']} cell {row['cell']}: atlas scale changed")


def sheet(output, case, folder):
    photos=sorted(folder.glob("s*-cell*.png"))
    if not photos:
        return
    grouped=[list(group) for _,group in groupby(photos,key=lambda p:p.name.split("-")[0])]
    tile=(146,137)
    w=max(8,max(map(len,grouped)))*tile[0]
    h=48+len(grouped)*tile[1]
    canvas=Image.new("RGB",(w,h),"#181e24")
    labels=ImageDraw.Draw(canvas)
    font=ImageFont.load_default(size=14)
    trace={int(r["display"]):r for r in map(json.loads,(folder/"display.jsonl").read_text(encoding="utf-8").splitlines()) if r["type"]=="frame" and r["player"]==1}
    labels.text((17,15),case,(221,236,243),font=ImageFont.load_default(size=19))
    for y,frames in enumerate(grouped):
        for x,photo in enumerate(frames):
            segment,step,_=photo.stem.split("-")
            row=trace[int(step)]
            foot_x,foot_y=row["landmarks"]["foot"]
            image=Image.open(photo).convert("RGB").crop((int(foot_x)-65,int(foot_y)-115,int(foot_x)+80,int(foot_y)+8))
            origin=(x*tile[0],48+y*tile[1])
            canvas.paste(image,origin)
            labels.rectangle((origin[0],origin[1]+121,origin[0]+144,origin[1]+136),fill="#181e24")
            labels.text((origin[0]+3,origin[1]+122),f"{'Idle' if segment=='s0' else 'J'+segment[-1]} | {step} : {row['cell']}",fill="#ccdde5",font=font)
    canvas.save(output)


def main():
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--effects-only",action="store_true",
                      help="只测量 candidate 目录的九组 Stage 5B 断面抓图")
    args.add_argument("before",type=Path,nargs="?")
    args.add_argument("candidate",type=Path)
    args.add_argument("output",type=Path)
    options=args.parse_args()
    options.output.mkdir(parents=True,exist_ok=True)
    if options.effects_only:
        csv_out(options.output/"fx-metrics.csv",
                effect_statistics(options.candidate,"stage5b",{},require_stage5b=True))
        return
    if options.before is None:
        args.error("完整对比需要 before、candidate 和 output 三个目录")
    capture=options.candidate if (options.candidate/"scale.jsonl").is_file() else options.candidate/"captures"
    scales,chest=calibration(capture)
    csv_out(options.output/"scale.csv",scales)
    transitions,strikes=frame_statistics(capture)
    csv_out(options.output/"transitions.csv",transitions)
    csv_out(options.output/"strikes.csv",strikes)
    csv_out(options.output/"fx-metrics.csv",
            effect_statistics(options.before/"effects","before",chest)
            +effect_statistics(options.candidate/"effects","candidate",chest))
    for folder in sorted(capture.glob("*-chain")):
        sheet(options.output/f"{folder.name}.png",folder.name,folder)


if __name__=="__main__":
    main()
