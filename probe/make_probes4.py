#!/usr/bin/env python3
"""Fourth probe set: colors whose lightness is 0.2 in decimals but a hair under it in binary floating point
(float32 for some, double for others). Which of them actool calls dark shows the arithmetic of its test."""
import sys
from pathlib import Path
from make_probes import color, icon


def main(root):
    root.mkdir(parents=True)
    # (max, min) in thousandths; "f" under 0.2 as float32 only, "d" as double too, "x" in neither
    pairs = [(203, 197, "f"), (210, 190, "f"), (225, 175, "f"), (239, 161, "f"), (282, 118, "d"), (290, 110, "d"),
             (298, 102, "d"), (344, 56, "d"), (350, 50, "d"), (364, 36, "d"), (300, 100, "x"), (260, 140, "x"),
             (380, 20, "x")]
    for hi, lo, kind in pairs:
        icon(root, f"edge-{kind}-{hi:04d}-{lo:04d}", {"solid": color("display-p3", hi / 1000, 0.2, lo / 1000, 1)})
    gray = lambda v: color("display-p3", v, v, v, 1)
    for top, bottom in [(203, 197), (290, 110), (350, 50), (150, 250), (120, 280), (199, 201)]:
        icon(root, f"edge-gradient-{top:04d}-{bottom:04d}", {"linear-gradient": [gray(top / 1000), gray(bottom / 1000)]})
    for hi, lo in [(203, 197), (290, 110), (350, 50), (404, 0), (405, 0), (406, 0)]:
        icon(root, f"edge-srgb-{hi:04d}-{lo:04d}", {"solid": color("srgb", hi / 1000, lo / 1000, lo / 1000, 1)})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
