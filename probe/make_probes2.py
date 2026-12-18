#!/usr/bin/env python3
"""Second probe set: where exactly the light background counts as dark. Fine steps around the thresholds the
first set showed (gray between 0.18 and 0.20, one channel between 0.3 and 0.5), colors with two and three
channels, other color spaces, alpha, gradients, automatic gradients."""
import sys
from pathlib import Path
from make_probes import color, icon


def n(v):
    return f"{round(v * 1000):04d}"


def main(root):
    root.mkdir(parents=True)
    p3 = lambda r, g, b, a=1: {"solid": color("display-p3", r, g, b, a)}
    srgb = lambda r, g, b, a=1: {"solid": color("srgb", r, g, b, a)}
    steps = lambda lo, hi, step: [round(lo + i * step, 3) for i in range(round((hi - lo) / step) + 1)]

    for v in steps(0.180, 0.200, 0.002):
        icon(root, f"gray-{n(v)}", p3(v, v, v))
    for v in steps(0.30, 0.50, 0.01):
        icon(root, f"red-{n(v)}", p3(v, 0, 0))
    for v in steps(0.30, 0.50, 0.02):
        icon(root, f"green-{n(v)}", p3(0, v, 0))
        icon(root, f"blue-{n(v)}", p3(0, 0, v))
    # max, mid and min apart: mid at 0, half and all of max, min at 0 and 0.1
    for low in [0, 0.1]:
        for ratio in [0.5, 1]:
            for v in steps(0.14, 0.50, 0.02):
                mid = round(low + (v - low) * ratio, 3)
                if v <= low:
                    continue
                icon(root, f"mix-{n(v)}-{n(mid)}-{n(low)}", p3(v, mid, low))
    for v in steps(0.14, 0.50, 0.02):
        if v > 0.1:
            icon(root, f"mix-{n(v)}-0100-0100", p3(v, 0.1, 0.1))
    for v in steps(0.18, 0.20, 0.004):
        icon(root, f"srgb-gray-{n(v)}", srgb(v, v, v))
        icon(root, f"grayspace-{n(v)}", {"solid": color("gray", v, 1)})
    for v in steps(0.30, 0.50, 0.02):
        icon(root, f"srgb-red-{n(v)}", srgb(v, 0, 0))
    for v, a in [(0.3, 0.5), (0.5, 0.3), (1, 0.1), (1, 0.19), (1, 0.3), (0.19, 0.5), (0.25, 0.5), (0.1, 0.01)]:
        icon(root, f"alpha-{n(v)}-{n(a)}", p3(v, v, v, a))
    gray = lambda v: color("display-p3", v, v, v, 1)
    for top, bottom in [(0, 0.3), (0.3, 0), (0, 0.36), (0, 0.38), (0, 0.4), (0.4, 0), (0, 0.5), (0.5, 0),
                        (0.1, 0.25), (0.1, 0.3), (0.15, 0.25), (0.18, 0.18), (0.19, 0.19), (0.2, 0.2),
                        (0.18, 0.2), (0.2, 0.18), (0.18, 0.22), (0.16, 0.22), (0.1, 0.5), (0.25, 0.25)]:
        icon(root, f"gradient-{n(top)}-{n(bottom)}", {"linear-gradient": [gray(top), gray(bottom)]})
    icon(root, "gradient-red-0500-black", {"linear-gradient": [color("display-p3", 0.5, 0, 0, 1), gray(0)]})
    icon(root, "gradient-red-0300-black", {"linear-gradient": [color("display-p3", 0.3, 0, 0, 1), gray(0)]})
    for v in [0.1, 0.16, 0.18, 0.19, 0.2, 0.22, 0.25, 0.3, 0.5]:
        icon(root, f"autogradient-gray-{n(v)}", {"automatic-gradient": gray(v)})
    for v in [0.3, 0.36, 0.38, 0.4, 0.42, 0.5]:
        icon(root, f"autogradient-red-{n(v)}", {"automatic-gradient": color("display-p3", v, 0, 0, 1)})
    ring = {"linear-gradient": [gray(1), color("display-p3", 0.8, 0.9, 1, 1)]}
    for v in [0.18, 0.2, 0.3]:
        icon(root, f"layerfill-gray-{n(v)}", p3(v, v, v), layer_fill=ring)
        icon(root, f"layerfill-solid-gray-{n(v)}", p3(v, v, v), layer_fill={"solid": color("display-p3", 1, 0.5, 0, 1)})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
