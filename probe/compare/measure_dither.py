"""Measure the two ordered dither patterns in Xcode 27.3 flat icons.

Supply the folder of compiled set 19 probes and an output path. Requires NumPy and
the lzfsecat reader from this directory. Only the light images of gray-1 and gray-2
are used. Their inputs are above black (no clipping) in the linear part of sRGB.
"""
import argparse
from pathlib import Path

import numpy as np
from flatdiff import flats


def residual(root, level):
    data = flats(root / f"gray-{level}" / "Assets.car")["UIAppearanceAny"]
    pixels = np.frombuffer(data, np.uint8).reshape(1024, 1024, 4)
    # Exclude the rim. Icon Composer rounds the input components to three decimals.
    return pixels[128:896, 128:896, 2::-1].astype(float) - 255 * round(level / 255, 3)


def midpoint(x, axes):
    # Each observation constrains its pre-quantization value to +/- half a step.
    # Take the midpoint of the tightest bounds, including when they cross slightly.
    return (x.max(axes) + x.min(axes)) / 2


def measure(root):
    samples = np.stack([residual(root, n) for n in (1, 2)])
    # 768 = 24 * 32. There are also six complete 127-pixel periods.
    def by_rgb_phase(x):
        return x.reshape(2, 24, 32, 24, 32, 3)

    rgb = by_rgb_phase(samples).mean((0, 1, 3))
    # The coprime periods sample different partners at each repetition. Isolate
    # one contribution at a time. The final rounding phase is common to R,G,B.
    for _ in range(12):
        shared = samples - np.tile(rgb, (24, 24, 1))
        shared = midpoint(shared[:, :762, :762].reshape(2, 6, 127, 6, 127, 3), (0, 1, 3, 5))
        shared -= shared.mean()
        remainder = samples - np.tile(shared, (7, 7))[:768, :768, None]
        rgb = midpoint(by_rgb_phase(remainder), (0, 1, 3))

    # Crop origin 128 is phase 0 of the background and phase 1 of the output.
    shared = np.roll(shared, (1, 1), axis=(0, 1))
    # Store a normalized byte per threshold. The two ranges are +/-1 and +/-0.5.
    return np.concatenate([np.rint((rgb.ravel() + 1) * 127.5),
                           np.floor((shared.ravel() + 0.5) * 256)]).clip(0, 255).astype(np.uint8)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.write_bytes(measure(args.root).tobytes())
