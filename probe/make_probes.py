#!/usr/bin/env python3
"""Icon Composer probe icons for Apple's actool: one white circle on backgrounds of many colors, and icons
with one to four groups. What actool makes of them shows when a dark layer takes the light background's fill
and how long the icon stack's records are."""
import json, sys
from pathlib import Path

CIRCLE = ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
          '<circle cx="512" cy="512" r="300" fill="{}"/></svg>')
GROUP = {"shadow": {"kind": "neutral", "opacity": 0.5}, "translucency": {"enabled": True, "value": 0.5}}


def color(space, *components):
    return f"{space}:" + ",".join(f"{c:.5f}" for c in components)


def icon(root, name, fill, groups=1, layer_fill=None, shape="#ffffff"):
    folder = root / f"{name}.icon"
    (folder / "Assets").mkdir(parents=True)
    (folder / "Assets/circle.svg").write_text(CIRCLE.format(shape))
    layer = {"image-name": "circle.svg", "name": "circle"}
    if layer_fill is not None:
        layer["fill"] = layer_fill
    doc = {"groups": [{"layers": [dict(layer)], **GROUP} for _ in range(groups)],
           "supported-platforms": {"squares": "shared"}}
    if fill is not None:
        doc["fill"] = fill
    (folder / "icon.json").write_text(json.dumps(doc, indent=2))


def main(root):
    root.mkdir(parents=True)
    solid = lambda *c, space="display-p3": {"solid": color(space, *c, 1)}
    for v in [0, 0.02, 0.04, 0.06, 0.08, 0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.22, 0.25, 0.3, 0.35, 0.4, 0.5, 0.6, 0.8, 1]:
        icon(root, f"gray-{round(v * 100):03d}", solid(v, v, v))
    for v in [0.1, 0.2, 0.3, 0.5, 0.75, 1]:
        icon(root, f"red-{round(v * 100):03d}", solid(v, 0, 0))
        icon(root, f"green-{round(v * 100):03d}", solid(0, v, 0))
        icon(root, f"blue-{round(v * 100):03d}", solid(0, 0, v))
    icon(root, "yellow", solid(1, 1, 0))
    icon(root, "cyan", solid(0, 1, 1))
    icon(root, "magenta", solid(1, 0, 1))
    icon(root, "brown", solid(0.3, 0.15, 0))
    icon(root, "navy", solid(0.125, 0.251, 0.376))
    icon(root, "srgb-black", solid(0, 0, 0, space="srgb"))
    icon(root, "srgb-gray-010", solid(0.1, 0.1, 0.1, space="srgb"))
    icon(root, "srgb-gray-030", solid(0.3, 0.3, 0.3, space="srgb"))
    icon(root, "gray-space-black", {"solid": color("gray", 0, 1)})
    icon(root, "gray-space-half", {"solid": color("gray", 0.5, 1)})
    icon(root, "black-half-alpha", {"solid": color("display-p3", 0, 0, 0, 0.5)})
    icon(root, "white-half-alpha", {"solid": color("display-p3", 1, 1, 1, 0.5)})
    black, white, dark = color("display-p3", 0, 0, 0, 1), color("display-p3", 1, 1, 1, 1), color("display-p3", 0.1, 0.1, 0.1, 1)
    icon(root, "gradient-black-black", {"linear-gradient": [black, black]})
    icon(root, "gradient-black-white", {"linear-gradient": [black, white]})
    icon(root, "gradient-white-black", {"linear-gradient": [white, black]})
    icon(root, "gradient-dark-black", {"linear-gradient": [dark, black]})
    icon(root, "automatic-gradient-black", {"automatic-gradient": black})
    icon(root, "automatic-gradient-white", {"automatic-gradient": white})
    icon(root, "no-fill", None)
    icon(root, "automatic", "automatic")
    icon(root, "system-dark", "system-dark")
    icon(root, "system-light", "system-light")
    ring = {"linear-gradient": [white, color("display-p3", 0.8, 0.9, 1, 1)]}
    icon(root, "black-layer-fill", solid(0, 0, 0), layer_fill=ring)
    icon(root, "blue-layer-fill", solid(0, 0, 1), layer_fill=ring)
    icon(root, "black-gray-shape", solid(0, 0, 0), shape="#808080")
    icon(root, "blue-gray-shape", solid(0, 0, 1), shape="#808080")
    for count in [1, 2, 3, 4]:
        icon(root, f"groups-{count}-blue", solid(0, 0, 1), groups=count)
        icon(root, f"groups-{count}-black", solid(0, 0, 0), groups=count)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
