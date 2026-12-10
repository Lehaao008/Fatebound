"""Audit the pixel data and measured landmarks of Stage 14's revised sheets."""

import hashlib
import json
import math
from pathlib import Path

from PIL import Image


WHITE_ATTACKS = tuple(f"E-bnb2-j{index}" for index in range(1, 7))
WHITE_BRIDGES = tuple(f"E-bnb2-link{index}{index + 1}" for index in range(1, 6))
DIRECTIONALS = tuple(
    f"E-{profile}-{skill}"
    for profile in ("bnb", "bnb2", "lg2")
    for skill in ("sj", "wj", "su", "wu")
)
BODIES = (*WHITE_ATTACKS, *WHITE_BRIDGES, *DIRECTIONALS, "E-assist-bnb")
EFFECTS = ("E-vfx-assist-hll-great-strength", "E-vfx-assist-qin-five-swords")
MAX_HILT_STEP = 44
MAX_HAND_STEP = 42
MAX_BLADE_TURN = 62
MAX_LINK_STEP = 28
MAX_LINK_TURN = 36


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def cold_color(red, green, blue):
    return green >= 68 and blue >= 88 and green - red >= 8 and blue - red >= 14 and blue - green >= -12


def largest_cluster(points):
    pending = set(points)
    largest = 0
    while pending:
        x, y = pending.pop()
        queue = [(x, y)]
        for px, py in queue:
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
                neighbor = (px + dx, py + dy)
                if neighbor in pending:
                    pending.remove(neighbor)
                    queue.append(neighbor)
        largest = max(largest, len(queue))
    return largest


def body_mask_and_contamination(frame, mark, sword):
    opaque = bytearray(frame.getchannel("A").tobytes())
    rgba = list(frame.getdata())
    cold = []
    shaft = None
    if sword:
        hx, hy = mark["hilt"]
        tx, ty = mark["weapon_tip"]
        wx, wy = mark["hand"]
        if not all(0 <= x < frame.width for x in (hx, tx, wx)) or not all(0 <= y < frame.height for y in (hy, ty, wy)):
            raise ValueError("hand or sword landmark lies outside its tile")
        dx, dy = tx - hx, ty - hy
        length = math.hypot(dx, dy)
        if not 25 <= length <= 110 or math.dist((hx, hy), (wx, wy)) > 22:
            raise ValueError("visible blade length or grip distance is out of range")
        shaft = hx, hy, dx, dy, length
        solid = sum(
            any(frame.getpixel((x, y))[3] == 255
                for x in range(max(0, round(hx + dx * t) - 2), min(frame.width, round(hx + dx * t) + 3))
                for y in range(max(0, round(hy + dy * t) - 2), min(frame.height, round(hy + dy * t) + 3)))
            for t in (0.10, 0.24, 0.40, 0.56, 0.72, 0.86, 0.96)
        )
        if solid < 6:
            raise ValueError("the grip-to-tip axis does not follow visible opaque pixels")
    cover = []
    for index, (r, g, b, a) in enumerate(rgba):
        if a == 0:
            continue
        y, x = divmod(index, frame.width)
        if shaft:
            hx, hy, ux, uy, length = shaft
            along = (x - hx) * ux + (y - hy) * uy
            across = (y - hy) * ux - (x - hx) * uy
            length_squared = ux * ux + uy * uy
            if 0 <= along <= length_squared + 8 * length and across * across <= 64 * length_squared:
                opaque[index] = 0
                continue
        if cold_color(r, g, b):
            cold.append((x, y))
        if sword:
            cover.append((x, y))
    if largest_cluster(cold) > 3 or len(cold) > 12:
        raise ValueError(f"cyan VFX pixels outside the physical blade: {len(cold)}")
    if sword and not any(math.dist((wx, wy), point) <= 6 for point in cover):
        raise ValueError("hand is not on the fighter silhouette")
    return Image.frombytes("L",frame.size,bytes(opaque)).convert("1",dither=Image.Dither.NONE).tobytes()


def turn_degrees(old, new):
    def axis(mark):
        return tuple(t - h for t, h in zip(mark["weapon_tip"], mark["hilt"]))
    a, b = axis(old), axis(new)
    dot = (a[0] * b[0] + a[1] * b[1]) / math.hypot(*a) / math.hypot(*b)
    return math.degrees(math.acos(max(-1.0,min(1.0,dot))))


def flat_cut(frame):
    alpha=frame.getchannel("A")
    box=alpha.getbbox()
    left, top, right, bottom = box
    if min(left, top, frame.width-right, frame.height-bottom) < 8:
        return True
    # A flat cut survives moving the cell inland during packing.
    def longest_run(values):
        run = best = 0
        for val in values:
            run = run + 1 if val else 0
            best = max(run,best)
        return best
    return (any(longest_run(alpha.crop((x,top,x+1,bottom)).tobytes()) > max(18, 0.12*(bottom-top))
                for x in (left,right-1))
            or longest_run(alpha.crop((left,top,right,top+1)).tobytes()) > max(18, 0.09*(right-left)))


def inspect_atlas(root, sprites, name, lock):
    src=sprites / f"{name}.png"
    marks=read_json(root / "data/landmarks" / f"{name}.json")
    png_sha=digest(src.read_bytes())
    if png_sha != lock[src.name] or png_sha != marks["sha256"]:
        raise ValueError("PNG hash differs from the rework lock or landmarks")
    with Image.open(src) as image:
        sheet=image.convert("RGBA")
    fx=name in EFFECTS
    cell=512 if fx else 256
    rows=3 if fx or name == "E-assist-bnb" else 4
    if sheet.size != (cell*4, cell*rows):
        raise ValueError(f"unexpected atlas dimensions {sheet.size}")
    if set(sheet.getchannel("A").getdata()) != {0,255}:
        raise ValueError("alpha must be binary")
    count=len(set((r,g,b) for r,g,b,a in sheet.getdata() if a))
    if not 64 <= count <= 128:
        raise ValueError(f"visible palette contains {count} colors")
    is_sword=name in (*WHITE_ATTACKS,*WHITE_BRIDGES,"E-bnb2-su")
    poses=set()
    reductions=[]
    previous=None
    hilt_max=hand_max=angle_max=0.0
    for index in range(4*rows):
        x,y=index%4*cell,index//4*cell
        frame=sheet.crop((x,y,x+cell,y+cell))
        mark=marks["landmarks"][index]
        box=frame.getchannel("A").getbbox()
        if not box or min(box[0],box[1],cell-box[2],cell-box[3]) < 1:
            raise ValueError(f"cell {index:02d} is empty or has opaque pixels on the atlas edge")
        if digest(frame.tobytes())!=mark["sha256"]:
            raise ValueError(f"cell {index:02d} hash differs from its landmarks")
        if fx:
            check_cut=name.endswith("great-strength") or index in (7,8)
            if check_cut and flat_cut(frame):
                raise ValueError(f"cell {index:02d} appears flat-cut")
            continue
        try:
            body=body_mask_and_contamination(frame,mark,is_sword)
        except ValueError as exc:
            raise ValueError(f"cell {index:02d} {exc}") from exc
        if digest(body) != mark["body_mask_sha256"]:
            raise ValueError(f"cell {index:02d} body silhouette hash differs")
        poses.add(body)
        body_bits=int.from_bytes(body,"big")
        if previous:
            diff=(body_bits ^ previous[0]).bit_count() / (body_bits | previous[0]).bit_count()
            reductions.append(diff)
            if is_sword:
                prior=previous[1]
                hilt=math.dist(mark["hilt"],prior["hilt"])
                hand=math.dist(mark["hand"],prior["hand"])
                angle=turn_degrees(prior,mark)
                hilt_max=max(hilt_max,hilt)
                hand_max=max(hand_max,hand)
                angle_max=max(angle_max,angle)
                if hilt > MAX_HILT_STEP or hand > MAX_HAND_STEP or angle > MAX_BLADE_TURN:
                    raise ValueError(f"cells {index-1:02d}->{index:02d} jump hilt={hilt:.1f}, hand={hand:.1f}, blade={angle:.1f}deg")
                if name in WHITE_BRIDGES and index==3 and (max(hilt,hand)>MAX_LINK_STEP or angle>MAX_LINK_TURN):
                    raise ValueError(f"live bridge 02->03 jumps {hilt:.1f}px/{hand:.1f}px/{angle:.1f}deg")
        previous=(body_bits,mark)
    if fx:
        return f"{name} {rows*4} cells, {count} colors, cut-edge checks pass"
    minimum=12 if name in WHITE_ATTACKS or name in WHITE_BRIDGES or name=="E-assist-bnb" else 10
    if len(poses)<minimum:
        raise ValueError(f"only {len(poses)} distinct body silhouettes")
    mid=reductions[3:11] if name in (*WHITE_ATTACKS,*WHITE_BRIDGES) else reductions[3:9] if name=="E-assist-bnb" else []
    if mid and sum(v>=0.035 for v in mid)<len(mid)//2:
        raise ValueError("middle cells hold nearly the same body silhouette")
    return f"{name} {len(poses)} distinct body masks, {count} colors, jump hilt={hilt_max:.1f}px hand={hand_max:.1f}px blade={angle_max:.1f}deg"


def audit(root, sprites):
    errors=[]
    results=[]
    lock=read_json(root / "data/config/stage14-rework-art-lock.json")["atlases"]
    ids=(*BODIES,*EFFECTS)
    if set(lock)!={name+".png" for name in ids}:
        errors.append("Stage 14 rework PNG roster differs from the lock")
    for name in ids:
        try:
            results.append(inspect_atlas(root,sprites,name,lock))
        except (OSError,ValueError,KeyError,IndexError,TypeError) as exc:
            errors.append(f"{name}: {exc}")
    return errors,results


if __name__ == "__main__":
    import sys
    root=Path(__file__).resolve().parent.parent
    errors,results=audit(root, root / "assets/sprites/enhanced")
    for result in results: print("PASS",result)
    for reason in errors: print("FAIL",reason)
    sys.exit(bool(errors))
