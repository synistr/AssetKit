"""Measure the 8-bit resolve independently from gradients and SVG antialiasing."""
import sys
from pathlib import Path
from make_probes12 import write
from make_probes16 import OFF, srgb, p3


def main(root):
    root.mkdir(parents=True)
    empty = {"shape.svg": ("", "")}
    layer = {"name": "shape", "image-name": "shape.svg", "glass": False}

    def solid(name, color):
        write(root, name, svgs=empty, group=OFF, layers=[layer], fill={"solid": color})

    # Different phases of a byte around neutral 48. Each icon covers the entire 32 x 32 period.
    for i in range(16):
        v = (48 + i / 16) / 255
        solid(f"phase-{i:02}", p3(v, v, v))

    for v in (0, 1, 2, 12, 31, 51, 76.5, 96, 127.5, 128, 160, 204, 224, 254, 255):
        solid(f"gray-{v:g}".replace(".", "_"), srgb(*([v / 255] * 3)))
    for name, rgb in [("ocean", (.2, .4, .6)), ("plum", (.5, .15, .55)), ("sand", (.81, .7, .33)),
                      ("red", (1, 0, 0)), ("green", (0, 1, 0)), ("white", (1, 1, 1))]:
        for label, fn in [("p3", p3), ("srgb", srgb)]:
            solid(f"{label}-{name}", fn(*rgb))
    solid("repeat-ocean", srgb(.2, .4, .6))
    for label, fn in [("p3", p3), ("srgb", srgb)]:
        for name, stops in [("gray", [(0, 0, 0), (1, 1, 1)]), ("color", [(.85,.5,.75), (.1,.9,.2)])]:
            write(root, f"ramp-{label}-{name}", svgs=empty, group=OFF, layers=[layer],
                  fill={"linear-gradient": [fn(*s) for s in stops]})
    for v in (0.2, 0.3, 0.8):
        write(root, f"tint-{round(v*100)}", group=OFF, fill={"solid": srgb(0, 0, 0)},
              layers=[dict(layer, fill={"solid": p3(v,v,v)})])


if __name__ == "__main__":
    main(Path(sys.argv[1]))
