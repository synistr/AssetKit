#!/usr/bin/env python3
"""Sixth probe set: the boundary of the layer rule (a layer's own fill gives way from lightness 0.85), its
alpha, layers with fill-specializations, shapes near the boundary, and a few icon fills (clear, tinted)."""
import sys
from pathlib import Path
from make_probes import color
from make_probes5 import write, n


def main(root):
    root.mkdir(parents=True)
    p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
    gray = lambda v, a=1: p3(v, v, v, a)
    blue, red, white = {"solid": p3(0, 0, 1)}, {"solid": p3(1, 0, 0)}, {"solid": p3(1, 1, 1)}
    dark = lambda value: {"appearance": "dark", "value": value}
    lf = lambda name, fill, **kw: write(root, f"lf-{name}", fill=blue, layer={"fill": fill}, **kw)

    for v in [0.849, 0.85, 0.851]:
        lf(f"gray-{n(v)}", {"solid": gray(v)})
    # lightness 0.85 in decimals; "d": under it in Double, "x": not
    for hi, lo, kind in [(0.861, 0.839, "d"), (0.9, 0.8, "x"), (0.95, 0.75, "x"), (0.977, 0.723, "d"), (1, 0.7, "x"),
                         (0.87, 0.83, "x"), (0.853, 0.847, "x"), (0.999, 0.701, "x"), (0.925, 0.775, "x")]:
        lf(f"edge-{kind}-{n(hi)}-{n(lo)}", {"solid": p3(hi, round((hi + lo) / 2, 3), lo)})
    for v in [0.85, 0.852, 0.854]:
        lf(f"srgb-gray-{n(v)}", {"solid": color("srgb", v, v, v, 1)})
        lf(f"grayspace-{n(v)}", {"solid": color("gray", v, 1)})
    for top, bottom in [(0.85, 0.85), (0.85, 0.849), (0.849, 1), (1, 0.85), (0.852, 0.848), (1, 0.849)]:
        lf(f"gradient-{n(top)}-{n(bottom)}", {"linear-gradient": [gray(top), gray(bottom)]})
    lf("gradient-alpha-top", {"linear-gradient": [gray(1, 0.5), p3(0.8, 0.9, 1)]})
    lf("gradient-alpha-both", {"linear-gradient": [gray(1, 0.5), p3(0.8, 0.9, 1, 0.25)]})
    write(root, "lf-half-white-on-half-red", fill={"solid": p3(0.9, 0.1, 0.1, 0.5)}, layer={"fill": {"solid": gray(1, 0.5)}})
    write(root, "lf-half-white-on-gradient", fill={"linear-gradient": [p3(0, 0, 1), p3(1, 0, 0)]}, layer={"fill": {"solid": gray(1, 0.5)}})
    write(root, "lf-white-on-black", fill={"solid": gray(0)}, layer={"fill": white})
    spec = lambda name, specs: write(root, f"lf-spec-{name}", fill=blue, layer={"fill-specializations": specs})
    spec("white-dark-automatic", [{"value": white}, dark("automatic")])
    spec("white-tinted-white", [{"value": white}, {"appearance": "tinted", "value": white}])
    spec("dark-white-only", [dark(white)])
    spec("orange-only", [{"value": {"solid": p3(1, 0.5, 0)}}])
    spec("white-dark-orange", [{"value": white}, dark({"solid": p3(1, 0.5, 0)})])
    for name in ["d0d0d0", "d4d4d4", "d6d6d6", "d8d8d8", "d9d9d9", "dadada"]:
        write(root, f"shape-{name}", fill=blue, shape=f"#{name}")
    clear = {"solid": p3(0, 0, 0, 0)}
    write(root, "spec-bare-clear", fill=clear)
    write(root, "spec-light-only-clear", specs=[{"value": clear}])
    write(root, "spec-tinted-gray", specs=[{"value": blue}, {"appearance": "tinted", "value": {"solid": color("gray", 0.5, 1)}}])
    write(root, "spec-tinted-extended-gray", specs=[{"value": blue}, {"appearance": "tinted", "value": {"solid": color("extended-gray", 0.5, 1)}}])
    write(root, "spec-dark-automatic-light-automatic", specs=[{"value": "automatic"}, dark("automatic")])


if __name__ == "__main__":
    main(Path(sys.argv[1]))
