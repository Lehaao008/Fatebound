"""Remove the baked source actor from the four Stage 12 compositing atlases."""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

MATTES = {
    "bnb-ice-arc": (355, 6),
    "bnb-ice-burst": (363, 8),
    "bnb-frost-mirror": (356, 6),
    "bnb2-sword-qi": (217, 6),
}
ROOT = Path(__file__).resolve().parents[1]


def clean(image, right, dilation):
    rgba = np.asarray(image).copy()
    actor = rgba[:512, :512, 3] > 32
    actor[:, right:] = False
    actor[430:, :] = False
    actor = ndimage.binary_dilation(actor, iterations=dilation)
    for index in range(12):
        x, y = index % 4 * 512, index // 4 * 512
        cell = rgba[y:y + 512, x:x + 512]
        red, green, blue, alpha = cell.astype(np.int16).transpose(2, 0, 1)
        ice_light = (blue >= red + 36) & (green >= red + 24) & (green >= blue * 0.72) & (green >= 130)
        cell[actor & ~ice_light] = 0
    return Image.fromarray(rgba)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="T1 vfx folder")
    args = parser.parse_args()
    for name, (right, dilation) in MATTES.items():
        path = f"E-vfx-{name}.png"
        with Image.open(args.source / path) as image:
            result = clean(image.convert("RGBA"), right, dilation)
        result.save(ROOT / "assets/sprites/enhanced" / path, optimize=True)


if __name__ == "__main__":
    main()
