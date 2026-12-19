#!/usr/bin/env python3
"""Fifth probe set, for three more rules:
spec-*   icons with fill-specializations: when do the dark layers take the light fill?
lf-*     layers with a fill of their own on a blue background: which fills give way to it in dark?
space-*  color space names: which does actool read, and what does it store? (fixture-*: catalogs kept)"""
import json, sys
from pathlib import Path
from make_probes import CIRCLE, GROUP, color


def n(v):
    return f"{round(v * 1000):04d}"


def write(root, name, fill=None, specs=None, layer=None, shape="#ffffff"):
    folder = root / f"{name}.icon"
    (folder / "Assets").mkdir(parents=True)
    (folder / "Assets/circle.svg").write_text(CIRCLE.format(shape))
    doc = {"groups": [{"layers": [{"image-name": "circle.svg", "name": "circle", **(layer or {})}], **GROUP}],
           "supported-platforms": {"squares": "shared"}}
    if fill is not None:
        doc["fill"] = fill
    if specs is not None:
        doc["fill-specializations"] = specs
    (folder / "icon.json").write_text(json.dumps(doc, indent=2))


def main(root):
    root.mkdir(parents=True)
    p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
    gray = lambda v, a=1: p3(v, v, v, a)
    steps = lambda lo, hi, step: [round(lo + i * step, 3) for i in range(round((hi - lo) / step) + 1)]
    blue, red, white = {"solid": p3(0, 0, 1)}, {"solid": p3(1, 0, 0)}, {"solid": p3(1, 1, 1)}
    dark = lambda value: {"appearance": "dark", "value": value}

    # --- an icon's own fills per appearance
    write(root, "spec-none-bare-fill", fill=blue)
    write(root, "spec-light-only", specs=[{"value": blue}])
    write(root, "spec-light-explicit", specs=[{"appearance": "light", "value": blue}])
    write(root, "spec-light-explicit-dark-red", specs=[{"appearance": "light", "value": blue}, dark(red)])
    write(root, "spec-dark-automatic", specs=[{"value": blue}, dark("automatic")])
    write(root, "spec-dark-same", specs=[{"value": blue}, dark(blue)])
    write(root, "spec-dark-systemdark", specs=[{"value": blue}, dark("system-dark")])
    write(root, "spec-dark-systemlight", specs=[{"value": blue}, dark("system-light")])
    write(root, "spec-dark-red", specs=[{"value": blue}, dark(red)])
    write(root, "spec-dark-red-first", specs=[dark(red), {"value": blue}])
    write(root, "spec-dark-autogradient", specs=[{"value": blue}, dark({"automatic-gradient": p3(1, 0, 0)})])
    write(root, "spec-dark-gradient", specs=[{"value": blue}, dark({"linear-gradient": [p3(1, 0, 0), p3(0, 0, 1)]})])
    write(root, "spec-dark-clear", specs=[{"value": blue}, dark({"solid": p3(0, 0, 0, 0)})])
    write(root, "spec-tinted-only", specs=[{"value": blue}, {"appearance": "tinted", "value": red}])
    write(root, "spec-dark-only", specs=[dark(red)])
    write(root, "spec-light-automatic-dark-red", specs=[{"value": "automatic"}, dark(red)])
    write(root, "spec-light-automatic-only", specs=[{"value": "automatic"}])
    write(root, "spec-light-systemlight-only", specs=[{"value": "system-light"}])
    write(root, "spec-light-white-only", specs=[{"value": white}])
    write(root, "spec-empty", specs=[])
    write(root, "spec-fill-and-dark-red", fill=blue, specs=[dark(red)])
    ring = {"linear-gradient": [p3(1, 1, 1), p3(0.8, 0.9, 1)]}
    write(root, "spec-dark-red-layer-ring", specs=[{"value": blue}, dark(red)], layer={"fill": ring})
    write(root, "spec-light-only-layer-ring", specs=[{"value": blue}], layer={"fill": ring})

    # --- a layer's own fill, on blue
    lf = lambda name, fill, **kw: write(root, f"lf-{name}", fill=blue, layer={"fill": fill}, **kw)
    for v in steps(0.800, 0.900, 0.004) + [0.95, 1.0]:
        lf(f"gray-{n(v)}", {"solid": gray(v)})
    for v in steps(0.60, 0.90, 0.02):
        lf(f"red-{n(v)}", {"solid": p3(1, v, v)})
    for v in steps(0.60, 0.90, 0.05):
        lf(f"blue-{n(v)}", {"solid": p3(v, v, 1)})
        lf(f"yellow-{n(v)}", {"solid": p3(1, 1, v)})
    lf("mix-1000-0900-0800", {"solid": p3(1, 0.9, 0.8)})
    lf("mix-1000-0500-0800", {"solid": p3(1, 0.5, 0.8)})
    lf("mix-0950-0850-0850", {"solid": p3(0.95, 0.85, 0.85)})
    lf("mix-0950-0900-0840", {"solid": p3(0.95, 0.9, 0.84)})
    lf("mix-0900-0900-0700", {"solid": p3(0.9, 0.9, 0.7)})
    for top, bottom in [(1, 0.6), (1, 0.7), (1, 0.76), (1, 0.78), (1, 0.8), (1, 0.84), (0.9, 0.9), (0.88, 0.92),
                        (0.8, 0.9), (0.9, 0.8), (0.86, 0.9), (0.84, 0.88), (0.6, 1), (0.8, 1)]:
        lf(f"gradient-{n(top)}-{n(bottom)}", {"linear-gradient": [gray(top), gray(bottom)]})
    lf("alpha-1000-0500", {"solid": gray(1, 0.5)})
    lf("alpha-1000-0100", {"solid": gray(1, 0.1)})
    lf("alpha-0900-0500", {"solid": gray(0.9, 0.5)})
    lf("alpha-0800-0500", {"solid": gray(0.8, 0.5)})
    for v in [0.84, 0.86, 0.88, 0.9, 0.902, 0.92]:
        lf(f"srgb-gray-{n(v)}", {"solid": color("srgb", v, v, v, 1)})
        lf(f"grayspace-{n(v)}", {"solid": color("gray", v, 1)})
    lf("shape-gray-white-fill", white, shape="#808080")
    lf("shape-black-white-fill", white, shape="#000000")
    lf("shape-black-orange-fill", {"solid": p3(1, 0.5, 0)}, shape="#000000")
    lf("autogradient-white", {"automatic-gradient": gray(1)})
    lf("autogradient-orange", {"automatic-gradient": p3(1, 0.5, 0)})
    write(root, "lf-white-no-background", layer={"fill": white})
    write(root, "lf-orange-no-background", layer={"fill": {"solid": p3(1, 0.5, 0)}})
    write(root, "lf-white-on-gradient", fill={"linear-gradient": [p3(0, 0, 1), p3(1, 0, 0)]}, layer={"fill": white})
    write(root, "lf-white-on-half-red", fill={"solid": p3(0.9, 0.1, 0.1, 0.5)}, layer={"fill": white})
    write(root, "lf-spec-white-only", fill=blue, layer={"fill-specializations": [{"value": white}]})
    write(root, "lf-spec-white-dark-white", fill=blue, layer={"fill-specializations": [{"value": white}, dark(white)]})
    # shapes without a fill: how light must the drawing be?
    for name, shape in [("f2f2f2", "#f2f2f2"), ("e6e6e6", "#e6e6e6"), ("e0e0e0", "#e0e0e0"), ("d9d9d9", "#d9d9d9"),
                        ("cccccc", "#cccccc"), ("b3b3b3", "#b3b3b3"), ("ffff00", "#ffff00"), ("cce6ff", "#cce6ff"),
                        ("ffcccc", "#ffcccc"), ("ffe6e6", "#ffe6e6")]:
        write(root, f"shape-{name}", fill=blue, shape=shape)

    # --- color space names
    names = ["srgb", "display-p3", "gray", "extended-srgb", "extended-gray", "extended-display-p3", "linear-srgb",
             "extended-linear-srgb", "linear-display-p3", "extended-linear-display-p3", "linear-gray",
             "extended-linear-gray", "gray-gamma-22", "generic-gray", "generic-rgb", "device-rgb", "device-gray",
             "adobe-rgb", "a98-rgb", "rec2020", "itur-2020", "rec709", "itur-709", "dci-p3", "p3", "prophoto-rgb",
             "rommrgb", "acescg", "lab", "xyz", "cmyk", "sRGB", "Display-P3", "extended-sRGB"]
    for name in names:
        parts = [0.5, 1] if "gray" in name else [0.5, 0.5, 0.5, 1]
        if name == "cmyk":
            parts = [0.5, 0.5, 0.5, 0.5, 1]
        write(root, f"space-{name.lower() if name.islower() else 'case-' + name.lower()}", fill={"solid": color(name, *parts)})
    esrgb = lambda *c: color("extended-srgb", *c)
    egray = lambda *c: color("extended-gray", *c)
    write(root, "fixture-extended-srgb", fill={"solid": esrgb(0.25, 0.5, 0.75, 1)})
    write(root, "fixture-extended-srgb-wide", fill={"solid": esrgb(1.2, -0.1, 0.5, 1)})
    write(root, "fixture-extended-srgb-digits", fill={"solid": "extended-srgb:1.23456,-0.12345,0.50049,1.00000"})
    write(root, "fixture-extended-gray", fill={"solid": egray(0.5, 1)})
    write(root, "fixture-extended-gray-wide", fill={"solid": egray(1.2, 0.5)})
    write(root, "fixture-extended-gradient", fill={"linear-gradient": [esrgb(1.2, -0.1, 0.5, 1), egray(0.5, 1)]})
    write(root, "fixture-extended-autogradient", fill={"automatic-gradient": esrgb(0.25, 0.5, 0.75, 1)})
    write(root, "fixture-extended-layer", fill=blue, layer={"fill": {"solid": esrgb(1, 0.5, 0, 1)}})
    write(root, "fixture-extended-layer-gray", fill=blue, layer={"fill": {"solid": egray(0.5, 1)}})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
