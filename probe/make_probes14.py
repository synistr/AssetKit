#!/usr/bin/env python3
"""Fourteenth probe set:
g-*      a group's defaults and specializations: shadow (missing, kind "none", no opacity, per appearance),
         translucency (missing, no value, disabled, per appearance), blur material, lighting, specular, hidden
icc-*    colors right at the boundaries an ICC conversion to Display P3 predicts (Apple's sRGB matrix, the exact
         sRGB curve in, Display P3's quantized curve out): sRGB 0.84999 gives way there and not in a plain one"""
import sys
from pathlib import Path
from make_probes import color
from make_probes12 import write

SHADOW = {"kind": "neutral", "opacity": 0.5}
TRANSLUCENCY = {"enabled": True, "value": 0.5}


def main(root):
    root.mkdir(parents=True)
    entry = lambda appearance, value: ({"appearance": appearance} if appearance else {}) | {"value": value}
    group = lambda **keys: write(root, keys.pop("name"), group=keys)

    group(name="g-empty")
    group(name="g-no-shadow", translucency=TRANSLUCENCY)
    group(name="g-no-translucency", shadow=SHADOW)
    for kind in ["none", "neutral", "layer-color"]:
        group(name=f"g-shadow-{kind}", shadow={"kind": kind, "opacity": 0.7}, translucency=TRANSLUCENCY)
        group(name=f"g-shadow-{kind}-no-opacity", shadow={"kind": kind}, translucency=TRANSLUCENCY)
    group(name="g-shadow-no-kind", shadow={"opacity": 0.7}, translucency=TRANSLUCENCY)
    group(name="g-shadow-specs-dark", shadow=SHADOW, translucency=TRANSLUCENCY,
          **{"shadow-specializations": [entry("dark", {"kind": "layer-color", "opacity": 0.8})]})
    group(name="g-shadow-specs-only", translucency=TRANSLUCENCY,
          **{"shadow-specializations": [entry(None, {"kind": "layer-color", "opacity": 0.3}),
                                        entry("dark", {"kind": "none", "opacity": 0.8})]})
    group(name="g-translucency-no-value", shadow=SHADOW, translucency={"enabled": True})
    group(name="g-translucency-no-enabled", shadow=SHADOW, translucency={"value": 0.6})
    group(name="g-translucency-disabled", shadow=SHADOW, translucency={"enabled": False, "value": 0.6})
    for name, specs in [("dark", [entry("dark", {"enabled": True, "value": 0.6})]),
                        ("tinted", [entry("tinted", {"enabled": True, "value": 0.6})]),
                        ("light-disabled", [entry("light", {"enabled": False, "value": 0.8})]),
                        ("default-disabled-dark", [entry(None, {"enabled": False, "value": 0.2}),
                                                   entry("dark", {"enabled": True, "value": 0.6})])]:
        group(name=f"g-translucency-specs-{name}", shadow=SHADOW, **{"translucency-specializations": specs})
    for name, specs in [("default-dark", [entry(None, 0.5), entry("dark", 0.8)]),
                        ("dark", [entry("dark", 0.8)]),
                        ("light", [entry("light", 0.8)])]:
        group(name=f"g-blur-specs-{name}", shadow=SHADOW, translucency=TRANSLUCENCY,
              **{"blur-material-specializations": specs})
    group(name="g-blur-null", shadow=SHADOW, translucency=TRANSLUCENCY, **{"blur-material": None})
    group(name="g-lighting-individual", shadow=SHADOW, translucency=TRANSLUCENCY, lighting="individual")
    group(name="g-specular-off", shadow=SHADOW, translucency=TRANSLUCENCY, specular=False)
    group(name="g-specular-specs-dark-off", shadow=SHADOW, translucency=TRANSLUCENCY,
          **{"specular-specializations": [entry("dark", False)]})
    group(name="g-opacity", shadow=SHADOW, translucency=TRANSLUCENCY, opacity=0.5)
    group(name="g-blend", shadow=SHADOW, translucency=TRANSLUCENCY, **{"blend-mode": "multiply"})
    group(name="g-hidden-specs-dark", shadow=SHADOW, translucency=TRANSLUCENCY,
          **{"hidden-specializations": [entry("dark", True)]})

    layer = lambda fill: [{"image-name": "shape.svg", "name": "shape", "fill": {"solid": fill}}]
    for space in ["srgb", "extended-srgb"]:
        for v in [0.84998, 0.84999]:
            write(root, f"icc-{space}-gray-{round(v * 1e5)}", layers=layer(color(space, v, v, v, 1)))
    for space in ["gray", "extended-gray"]:
        for v in [0.84998, 0.84999]:
            write(root, f"icc-{space}-{round(v * 1e5)}", layers=layer(color(space, v, 1)))
    for name, rgb in [("red", lambda v: (1, v, v)), ("blue", lambda v: (v, v, 1)), ("green", lambda v: (v, 1, v))]:
        for v in {"red": [0.73443, 0.73447], "blue": [0.72075, 0.72079], "green": [0.67856, 0.67860]}[name]:
            write(root, f"icc-srgb-{name}-{round(v * 1e5)}", layers=layer(color("srgb", *rgb(v), 1)))
    for v in [0.41812, 0.41816]:
        write(root, f"icc-dark-srgb-blue-{round(v * 1e5)}", fill={"solid": color("srgb", 0, 0, v, 1)})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
