#!/usr/bin/env python3
"""Fifteenth probe set, for the flat pre-rendered icon (pixels) and a few record leftovers:
px-bg-*     backgrounds alone (an empty SVG layer): solid colors, two-stop gradients, automatic gradients
px-tr-*     a glass circle or square with translucency, gray or white, at 0, 0.2, 0.5, 0.8, placed and sized
px-glass-*  glass highlights on a dark shape, without translucency
px-shadow-* shadows on a white background
left-*      fill and fill-specializations both set; a <use> of a <g> and of an <svg>"""
import sys
from pathlib import Path
from make_probes import color
from make_probes12 import write, BLUE, WHITE

p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
srgb = lambda r, g, b, a=1: color("srgb", r, g, b, a)
OFF = {"translucency": {"enabled": False, "value": 0}, "shadow": {"kind": "none", "opacity": 0}}


def main(root):
    root.mkdir(parents=True)
    entry = lambda appearance, value: ({"appearance": appearance} if appearance else {}) | {"value": value}
    circle = lambda fill, r=300, cx=512, cy=512: f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}"/>'
    square = lambda fill: f'<rect x="212" y="212" width="600" height="600" fill="{fill}"/>'
    layer = lambda **keys: [{"image-name": "shape.svg", "name": "shape", **keys}]
    empty = {"shape.svg": ("", "")}

    # --- backgrounds alone
    for name, fill in [("p3-red", {"solid": p3(1, 0, 0)}), ("p3-green", {"solid": p3(0, 1, 0)}),
                       ("p3-gray50", {"solid": p3(0.5, 0.5, 0.5)}), ("srgb-red", {"solid": srgb(1, 0, 0)}),
                       ("srgb-teal", {"solid": srgb(0.2, 0.6, 0.6)}),
                       ("lg-black-white", {"linear-gradient": [p3(0, 0, 0), p3(1, 1, 1)]}),
                       ("lg-red-green", {"linear-gradient": [p3(1, 0, 0), p3(0, 1, 0)]}),
                       ("lg-srgb-red-blue", {"linear-gradient": [srgb(1, 0, 0), srgb(0, 0, 1)]}),
                       ("lg-white-clear", {"linear-gradient": [p3(1, 1, 1), p3(1, 1, 1, 0)]}),
                       ("ag-red", {"automatic-gradient": p3(1, 0, 0)}), ("ag-green", {"automatic-gradient": p3(0, 1, 0)}),
                       ("ag-white", {"automatic-gradient": p3(1, 1, 1)}), ("ag-black", {"automatic-gradient": p3(0, 0, 0)}),
                       ("ag-gray50", {"automatic-gradient": p3(0.5, 0.5, 0.5)}),
                       ("ag-navy", {"automatic-gradient": srgb(0.12549, 0.25098, 0.37647)}),
                       ("ag-lightblue", {"automatic-gradient": p3(0.6, 0.8, 1)}),
                       ("ag-orange", {"automatic-gradient": p3(1, 0.5, 0)})]:
        write(root, f"px-bg-{name}", svgs=empty, group=OFF, layers=layer(glass=False), fill=fill)

    # --- translucency on glass shapes (black background so the shape shows)
    black = {"solid": p3(0, 0, 0)}
    for shape, body in [("gray", circle("#808080")), ("white", circle("#ffffff"))]:
        for v in [0, 0.2, 0.5, 0.8]:
            group = {"translucency": {"enabled": v > 0, "value": v}, "shadow": {"kind": "none", "opacity": 0}}
            write(root, f"px-tr-{shape}-{round(v * 10)}", svgs={"shape.svg": (body, "")}, group=group, fill=black)
    tr5 = {"translucency": {"enabled": True, "value": 0.5}, "shadow": {"kind": "none", "opacity": 0}}
    write(root, "px-tr-white-small-top", svgs={"shape.svg": (circle("#ffffff", r=150, cy=300), "")}, group=tr5, fill=black)
    write(root, "px-tr-white-square", svgs={"shape.svg": (square("#ffffff"), "")}, group=tr5, fill=black)
    write(root, "px-tr-white-nonglass", svgs={"shape.svg": (circle("#ffffff"), "")}, group=tr5, fill=black,
          layers=layer(glass=False))

    # --- glass highlights alone
    for name, body, fill in [("black-on-blue", circle("#000000"), BLUE), ("gray-on-black", circle("#808080"), black),
                             ("square-gray-on-black", square("#808080"), black)]:
        write(root, f"px-glass-{name}", svgs={"shape.svg": (body, "")}, group=OFF, fill=fill)

    # --- shadows on white
    for kind, opacity in [("neutral", 0.5), ("neutral", 1), ("layer-color", 0.5), ("layer-color", 1)]:
        write(root, f"px-shadow-{kind}-{round(opacity * 10)}", svgs={"shape.svg": (circle("#ff0000"), "")},
              group={"translucency": {"enabled": False, "value": 0}, "shadow": {"kind": kind, "opacity": opacity}},
              layers=layer(glass=False), fill=WHITE)

    # --- record leftovers
    write(root, "left-fill-and-specs", specs=[entry(None, {"solid": p3(1, 0, 0)}), entry("dark", {"solid": p3(0, 1, 0)})])
    write(root, "left-layer-fill-and-specs", layers=layer(fill={"solid": p3(1, 0.5, 0)},
                                                          **{"fill-specializations": [entry(None, WHITE)]}))
    rect = '<rect x="212" y="212" width="600" height="600" fill="#ffffff"/>'
    write(root, "left-svg-use-g-black", svgs={"shape.svg": (rect + '<defs><g id="g"><rect width="5" height="5"/></g></defs>'
                                                            '<use href="#g"/>', "")})
    write(root, "left-svg-use-svg-black", svgs={"shape.svg": (rect + '<defs><svg id="s"><rect width="5" height="5"/></svg></defs>'
                                                              '<use href="#s"/>', "")})
    write(root, "left-svg-child-spaced-black", svgs={"shape.svg": ('<style>.a{fill:#ffffff} g > .a{fill:#000000}</style><g>'
                                                                   '<rect x="212" y="212" width="600" height="600" class="a"/></g>', "")})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
