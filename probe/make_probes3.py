#!/usr/bin/env python3
"""Third probe set: the dark-background rule (lightness of the light fill in Display P3 below 0.2) for colors
of other color spaces, for gradients of two hues, for layers with a fill of their own and for icons with a
dark fill of their own."""
import json, sys
from pathlib import Path
from make_probes import color, icon


def n(v):
    return f"{round(v * 1000):04d}"


def main(root):
    root.mkdir(parents=True)
    p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
    srgb = lambda r, g, b, a=1: color("srgb", r, g, b, a)
    steps = lambda lo, hi, step: [round(lo + i * step, 3) for i in range(round((hi - lo) / step) + 1)]

    for v in steps(0.200, 0.220, 0.002):
        icon(root, f"srgb-gray-{n(v)}", {"solid": srgb(v, v, v)})
    for v in steps(0.200, 0.230, 0.002):
        icon(root, f"grayspace-{n(v)}", {"solid": color("gray", v, 1)})
    for v in steps(0.400, 0.420, 0.002):
        icon(root, f"srgb-red-{n(v)}", {"solid": srgb(v, 0, 0)})
    for v in steps(0.30, 0.44, 0.01):
        icon(root, f"srgb-green-{n(v)}", {"solid": srgb(0, v, 0)})
    for v in steps(0.400, 0.440, 0.004):
        icon(root, f"srgb-blue-{n(v)}", {"solid": srgb(0, 0, v)})
    for v in [0.3, 0.34, 0.36, 0.38, 0.4, 0.42, 0.46]:
        icon(root, f"srgb-yellow-{n(v)}", {"solid": srgb(v, v, 0)})
    # more digits than three: is the color rounded before the test?
    for v in ["0.19940", "0.19960", "0.19990", "0.19996", "0.20004"]:
        icon(root, f"digits-{v[2:]}", {"solid": f"display-p3:{v},{v},{v},1.00000"})
    for name in ["extended-srgb", "extended-display-p3", "extended-linear-srgb", "linear-srgb", "extended-gray"]:
        for v in [0.1, 0.19, 0.21, 0.3, 0.5]:
            parts = [v, 1] if name == "extended-gray" else [v, v, v, 1]
            icon(root, f"space-{name}-{n(v)}", {"solid": color(name, *parts)})
    # gradients of two hues: the mean of the stops' lightness, or the lightness of the mean color?
    for v in [0.3, 0.38, 0.4, 0.5, 0.6, 0.7, 0.78, 0.8, 0.82, 1]:
        icon(root, f"gradient-red-green-{n(v)}", {"linear-gradient": [p3(v, 0, 0), p3(0, v, 0)]})
    icon(root, "gradient-white-0000", {"linear-gradient": [p3(1, 1, 1), p3(0, 0, 0)]})
    icon(root, "gradient-srgb-0190-0210", {"linear-gradient": [srgb(0.19, 0.19, 0.19), srgb(0.21, 0.21, 0.21)]})
    icon(root, "gradient-srgb-0200-0220", {"linear-gradient": [srgb(0.2, 0.2, 0.2), srgb(0.22, 0.22, 0.22)]})
    # layers with a fill of their own, on a blue (light enough) background
    blue = {"solid": p3(0, 0, 1)}
    for v in [1, 0.95, 0.9, 0.8, 0.7, 0.6, 0.5, 0.3]:
        icon(root, f"layer-solid-gray-{n(v)}", blue, layer_fill={"solid": p3(v, v, v)})
    icon(root, "layer-solid-lightblue", blue, layer_fill={"solid": p3(0.8, 0.9, 1)})
    icon(root, "layer-solid-orange", blue, layer_fill={"solid": p3(1, 0.5, 0)})
    icon(root, "layer-solid-yellow", blue, layer_fill={"solid": p3(1, 1, 0)})
    icon(root, "layer-gradient-white-lightblue", blue, layer_fill={"linear-gradient": [p3(1, 1, 1), p3(0.8, 0.9, 1)]})
    icon(root, "layer-gradient-white-orange", blue, layer_fill={"linear-gradient": [p3(1, 1, 1), p3(1, 0.5, 0)]})
    icon(root, "layer-gradient-orange-white", blue, layer_fill={"linear-gradient": [p3(1, 0.5, 0), p3(1, 1, 1)]})
    icon(root, "layer-gradient-orange-red", blue, layer_fill={"linear-gradient": [p3(1, 0.5, 0), p3(1, 0, 0)]})
    icon(root, "layer-gradient-white-gray", blue, layer_fill={"linear-gradient": [p3(1, 1, 1), p3(0.5, 0.5, 0.5)]})
    icon(root, "layer-gradient-white-white", blue, layer_fill={"linear-gradient": [p3(1, 1, 1), p3(1, 1, 1)]})
    # icons with a dark fill of their own
    for name, light, dark in [("black-red", p3(0, 0, 0), p3(1, 0, 0)), ("blue-red", p3(0, 0, 1), p3(1, 0, 0)),
                              ("white-black", p3(1, 1, 1), p3(0, 0, 0)), ("blue-darkgray", p3(0, 0, 1), p3(0.1, 0.1, 0.1))]:
        icon(root, f"darkfill-{name}", None)
        path = root / f"darkfill-{name}.icon/icon.json"
        doc = json.loads(path.read_text())
        doc["fill-specializations"] = [{"value": {"solid": light}}, {"appearance": "dark", "value": {"solid": dark}}]
        path.write_text(json.dumps(doc, indent=2))
    icon(root, "darkfill-blue-systemdark", None)
    path = root / "darkfill-blue-systemdark.icon/icon.json"
    doc = json.loads(path.read_text())
    doc["fill-specializations"] = [{"value": {"solid": p3(0, 0, 1)}}, {"appearance": "dark", "value": "system-dark"}]
    path.write_text(json.dumps(doc, indent=2))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
