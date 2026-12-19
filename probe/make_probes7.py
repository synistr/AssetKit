#!/usr/bin/env python3
"""Seventh probe set: colors of other spaces right at the two boundaries (a dark background under 0.2, a light
layer fill from 0.85), to see what their conversion to Display P3 makes of them."""
import sys
from pathlib import Path
from make_probes import color
from make_probes5 import write, n


def main(root):
    root.mkdir(parents=True)
    blue = {"solid": color("display-p3", 0, 0, 1, 1)}
    lf = lambda name, fill: write(root, f"lf-{name}", fill=blue, layer={"fill": fill})
    for v in [0.845, 0.848, 0.849, 0.8495, 0.8499]:
        lf(f"srgb-gray-{round(v * 10000):05d}", {"solid": f"srgb:{v:.5f},{v:.5f},{v:.5f},1.00000"})
    for v in [0.848, 0.849]:
        lf(f"grayspace-{n(v)}", {"solid": color("gray", v, 1)})
    lf("extended-gray-0849", {"solid": color("extended-gray", 0.849, 1)})
    lf("extended-gray-0850", {"solid": color("extended-gray", 0.85, 1)})
    for v in [0.68, 0.7, 0.72, 0.74, 0.76, 0.78, 0.8]:
        lf(f"srgb-red-{n(v)}", {"solid": color("srgb", 1, v, v, 1)})
        lf(f"srgb-blue-{n(v)}", {"solid": color("srgb", v, v, 1, 1)})
    for v in [0.2005, 0.201, 0.2015]:
        write(root, f"dark-srgb-gray-{round(v * 10000):05d}", fill={"solid": f"srgb:{v:.5f},{v:.5f},{v:.5f},1.00000"})
    write(root, "dark-grayspace-0201", fill={"solid": color("gray", 0.201, 1)})
    write(root, "dark-extended-gray-0200", fill={"solid": color("extended-gray", 0.2, 1)})
    write(root, "dark-extended-srgb-0200", fill={"solid": color("extended-srgb", 0.2, 0.2, 0.2, 1)})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
