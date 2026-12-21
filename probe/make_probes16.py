#!/usr/bin/env python3
"""Sixteenth probe set, for the flat pre-rendered icon (pixels):
px-ag-*      automatic-gradient backgrounds: a gray ramp, colors of moderate saturation (their stops stay inside
             sRGB), light colors around where the gradient turns from lighter-on-top to darker-at-the-bottom
px-lag-*     a layer filled with an automatic gradient or a two-stop gradient, on white
px-tint-*    colored layers in the tinted appearance
px-mix-*     a half-transparent colored layer over another color (where the working space shows)"""
import sys
from pathlib import Path
from make_probes import color
from make_probes12 import write

p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
srgb = lambda r, g, b, a=1: color("srgb", r, g, b, a)
OFF = {"translucency": {"enabled": False, "value": 0}, "shadow": {"kind": "none", "opacity": 0}}
WHITE, BLACK = {"solid": p3(1, 1, 1)}, {"solid": p3(0, 0, 0)}


def main(root):
    root.mkdir(parents=True)
    layer = lambda **keys: [{"image-name": "shape.svg", "name": "shape", "glass": False, **keys}]
    empty = {"shape.svg": ("", "")}
    square = {"shape.svg": ('<rect x="212" y="212" width="600" height="600" fill="#ffffff"/>', "")}

    # --- automatic-gradient backgrounds
    for v in [0.1, 0.2, 0.3, 0.4, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9, 0.95]:
        write(root, f"px-ag-gray{round(v * 100):02d}", svgs=empty, group=OFF, layers=layer(),
              fill={"automatic-gradient": p3(v, v, v)})
    colors = [("p3", (0.4, 0.2, 0.2)), ("p3", (0.2, 0.4, 0.2)), ("p3", (0.2, 0.2, 0.4)), ("p3", (0.3, 0.4, 0.5)),
              ("p3", (0.6, 0.4, 0.3)), ("p3", (0.45, 0.35, 0.6)), ("p3", (0.3, 0.3, 0.15)), ("p3", (0.5, 0.45, 0.4)),
              ("p3", (0.5, 0.35, 0.2)), ("p3", (0.5, 0.25, 0.1)), ("p3", (0.7, 0.6, 0.5)), ("p3", (0.6, 0.7, 0.8)),
              ("p3", (0.75, 0.65, 0.55)), ("p3", (0.8, 0.7, 0.6)), ("p3", (0.9, 0.8, 0.7)), ("p3", (0.7, 0.9, 0.8)),
              ("p3", (0.8, 0.85, 0.95)), ("p3", (0.95, 0.9, 0.6)), ("p3", (0.85, 0.7, 0.75)), ("p3", (0.75, 0.75, 0.9)),
              ("srgb", (0.3, 0.5, 0.7)), ("srgb", (0.9, 0.6, 0.3))]
    for space, (r, g, b) in colors:
        make = p3 if space == "p3" else srgb
        name = f"px-ag-{space}-{round(r * 100):02d}-{round(g * 100):02d}-{round(b * 100):02d}"
        write(root, name, svgs=empty, group=OFF, layers=layer(), fill={"automatic-gradient": make(r, g, b)})

    # --- layer fills on white
    for name, fill in [("ag-dark", {"automatic-gradient": p3(0.2, 0.3, 0.5)}),
                       ("ag-light", {"automatic-gradient": p3(0.8, 0.85, 0.95)}),
                       ("lg-red-green", {"linear-gradient": [p3(1, 0, 0), p3(0, 1, 0)]}),
                       ("lg-gray", {"linear-gradient": [p3(0.2, 0.2, 0.2), p3(0.8, 0.8, 0.8)]})]:
        write(root, f"px-lag-{name}", svgs=square, group=OFF, layers=layer(fill=fill), fill=WHITE)

    # --- tinted
    for name, fill in [("p3-red", p3(1, 0, 0)), ("p3-green", p3(0, 1, 0)), ("srgb-blue", srgb(0, 0, 1)),
                       ("p3-teal", p3(0.2, 0.6, 0.6))]:
        write(root, f"px-tint-{name}", svgs=square, group=OFF, layers=layer(fill={"solid": fill}), fill=BLACK)

    # --- half-transparent layer over a color
    for name, fill, bg in [("p3-red-on-green", p3(1, 0, 0), p3(0, 1, 0)), ("srgb-red-on-green", srgb(1, 0, 0), srgb(0, 1, 0)),
                           ("p3-blue-on-yellow", p3(0, 0, 1), p3(1, 1, 0))]:
        write(root, f"px-mix-{name}", svgs=square, group=OFF, layers=layer(fill={"solid": fill}, opacity=0.5),
              fill={"solid": bg})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
