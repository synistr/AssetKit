#!/usr/bin/env python3
"""Twelfth probe set, for what x86sim/AssetKit#9-#11 left:
le-*     "appearance": "light" entries in every kind of specialization: which value does each appearance get?
css-*, svg-*, color-*  the SVG reader's unprobed corners (unfilled SVG layers on blue)
preset-* system-light and system-dark as a layer's fill: the facet names
facet-*  the same icon compiled twice, to see whether actool's facet identifiers are deterministic
flat-*   one glass effect at a time, for the flat pre-rendered icon"""
import json, sys
from pathlib import Path
from make_probes import color
from make_probes8 import SQUARE, CIRCLE

DOC = ('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1024" '
       'height="1024" viewBox="0 0 1024 1024"{}>{}</svg>')
GROUP = {"shadow": {"kind": "neutral", "opacity": 0.5}, "translucency": {"enabled": True, "value": 0.5}}
p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
BLUE, RED, GREEN = {"solid": p3(0, 0, 1)}, {"solid": p3(1, 0, 0)}, {"solid": p3(0, 1, 0)}
WHITE, ORANGE = {"solid": p3(1, 1, 1)}, {"solid": p3(1, 0.5, 0)}


def write(root, name, svgs=None, layers=None, group=None, fill=BLUE, specs=None):
    """svgs: file name -> (body, root attributes); layers: the group's layers (default: one, "shape.svg")."""
    folder = root / f"{name}.icon"
    (folder / "Assets").mkdir(parents=True)
    for file, (body, attrs) in (svgs or {"shape.svg": (CIRCLE.format("#ffffff"), "")}).items():
        (folder / "Assets" / file).write_text(DOC.format(attrs, body))
    doc = {"groups": [{"layers": layers or [{"image-name": "shape.svg", "name": "shape"}], **(group or GROUP)}],
           "supported-platforms": {"squares": "shared"}}
    if fill is not None:
        doc["fill"] = fill
    if specs is not None:
        doc["fill-specializations"] = specs
    (folder / "icon.json").write_text(json.dumps(doc, indent=2))


def main(root):
    root.mkdir(parents=True)
    entry = lambda appearance, value: ({"appearance": appearance} if appearance else {}) | {"value": value}

    # --- "appearance": "light" in each kind of specialization
    for name, specs in [("fill-light-red", [entry("light", RED)]),
                        ("fill-blue-light-red", [entry(None, BLUE), entry("light", RED)]),
                        ("fill-light-red-dark-green", [entry("light", RED), entry("dark", GREEN)]),
                        ("fill-light-red-tinted-green", [entry("light", RED), entry("tinted", GREEN)])]:
        write(root, f"le-{name}", fill=None, specs=specs)
    layer = lambda **keys: [{"image-name": "shape.svg", "name": "shape", **keys}]
    for name, specs in [("layer-light-white-dark-orange", [entry("light", WHITE), entry("dark", ORANGE)]),
                        ("layer-light-white-tinted-orange", [entry("light", WHITE), entry("tinted", ORANGE)]),
                        ("layer-light-orange-dark-white", [entry("light", ORANGE), entry("dark", WHITE)])]:
        write(root, f"le-{name}", layers=layer(**{"fill-specializations": specs}))
    for name, specs in [("opacity-light", [entry("light", 0.5)]),
                        ("opacity-default-light", [entry(None, 1), entry("light", 0.5)]),
                        ("opacity-light-dark", [entry("light", 0.5), entry("dark", 0.8)]),
                        ("opacity-default-dark", [entry(None, 0.5), entry("dark", 0.8)])]:
        write(root, f"le-{name}", layers=layer(**{"opacity-specializations": specs}))
    for name, specs in [("blend-light", [entry("light", "lighten")]),
                        ("blend-default-light", [entry(None, "normal"), entry("light", "lighten")]),
                        ("blend-default-dark", [entry(None, "normal"), entry("dark", "lighten")])]:
        write(root, f"le-{name}", layers=layer(**{"blend-mode-specializations": specs}))
    for name, specs in [("translucency-light", [entry("light", {"enabled": True, "value": 0.8})]),
                        ("translucency-default-light", [entry(None, {"enabled": True, "value": 0.2}),
                                                         entry("light", {"enabled": True, "value": 0.8})]),
                        ("translucency-default-dark", [entry(None, {"enabled": True, "value": 0.2}),
                                                        entry("dark", {"enabled": True, "value": 0.8})])]:
        write(root, f"le-{name}", group={"shadow": GROUP["shadow"], "translucency-specializations": specs})
    two = {"white.svg": (CIRCLE.format("#ffffff"), ""), "orange.svg": (SQUARE.format('fill="#ff8000"'), "")}
    image = lambda *entries: [{"image-name-specializations": list(entries), "name": "shape"}]
    write(root, "le-image-default-light", svgs=two, layers=image(entry(None, "white.svg"), entry("light", "orange.svg")))
    write(root, "le-image-default-dark", svgs=two, layers=image(entry(None, "white.svg"), entry("dark", "orange.svg")))
    write(root, "le-image-light-only", svgs=two, layers=image(entry("light", "orange.svg")))
    write(root, "le-image-light-dark", svgs=two, layers=image(entry("light", "white.svg"), entry("dark", "orange.svg")))

    # --- the SVG reader's corners: one unfilled SVG on blue
    def svg(name, body, attrs=""):
        write(root, name, svgs={"shape.svg": (body, attrs)})
    rect = lambda attrs: SQUARE.format(attrs)
    svg("css-order-later-black", "<style>.a{fill:#ffffff} .a{fill:#000000}</style>" + rect('class="a"'))
    svg("css-order-later-white", "<style>.a{fill:#000000} .a{fill:#ffffff}</style>" + rect('class="a"'))
    svg("css-class-over-tag-later", "<style>.a{fill:#000000} rect{fill:#ffffff}</style>" + rect('class="a"'))
    svg("css-tag-before-class", "<style>rect{fill:#000000} .a{fill:#ffffff}</style>" + rect('class="a"'))
    svg("css-id-over-class", "<style>#r{fill:#ffffff} .a{fill:#000000}</style>" + rect('class="a" id="r"'))
    svg("css-descendant-black", "<style>.a{fill:#ffffff} g .a{fill:#000000}</style><g>" + rect('class="a"') + "</g>")
    svg("css-child-black", "<style>.a{fill:#ffffff} g>.a{fill:#000000}</style><g>" + rect('class="a"') + "</g>")
    svg("css-universal-white", "<style>*{fill:#ffffff}</style>" + rect(""))
    svg("css-attribute-white", "<style>[id=r]{fill:#ffffff}</style>" + rect('id="r"'))
    svg("css-pseudo-white", "<style>rect:first-child{fill:#ffffff}</style>" + rect(""))
    svg("css-two-classes-white", "<style>.a.b{fill:#ffffff}</style>" + rect('class="a b"'))
    svg("css-important-black", "<style>.a{fill:#000000 !important}</style>" + rect('class="a" fill="#ffffff"'))
    svg("css-in-defs-white", "<defs><style>.cls-1{fill:#fff;}</style></defs>" + rect('class="cls-1"'))
    svg("css-group-class-white", "<style>.a{fill:#ffffff}</style><g class=\"a\">" + rect("") + "</g>")
    svg("color-srgb-white", rect('fill="color(srgb 1 1 1)"'))
    svg("color-rebeccapurple", rect('fill="rebeccapurple"'))
    svg("color-unknown", rect('fill="notacolor"'))
    svg("color-root-current-white", rect('fill="currentColor"'), ' color="#ffffff"')
    svg("svg-stroke-only-white", '<circle cx="512" cy="512" r="300" fill="none" stroke="#ffffff" stroke-width="40"/>')
    svg("svg-href-own-black-ref-white", '<defs><linearGradient id="a"><stop offset="0" stop-color="#ffffff"/>'
        '<stop offset="1" stop-color="#ffffff"/></linearGradient><linearGradient id="b" href="#a">'
        '<stop offset="0" stop-color="#000000"/><stop offset="1" stop-color="#000000"/></linearGradient></defs>'
        + rect('fill="url(#b)"'))
    svg("svg-xlink-href-black", '<defs><linearGradient id="a"><stop offset="0" stop-color="#000000"/></linearGradient>'
        '<linearGradient id="b" xlink:href="#a"/></defs>' + rect('fill="url(#b)"'))
    svg("svg-anchor-black", rect('fill="#ffffff"') + '<a href="#"><rect x="312" y="312" width="400" height="400"/></a>')
    svg("svg-nested-svg-black", rect('fill="#ffffff"') + '<svg x="0" y="0" width="10" height="10"><rect width="5" height="5"/></svg>')
    svg("svg-pattern-outside-defs-black", rect('fill="#ffffff"')
        + '<pattern id="p" width="10" height="10"><rect width="5" height="5" fill="#000000"/></pattern>')
    svg("svg-clip-outside-defs-black", rect('fill="#ffffff"') + '<clipPath id="c"><rect width="5" height="5" fill="#000000"/></clipPath>')
    svg("svg-mask-outside-defs-black", rect('fill="#ffffff"') + '<mask id="m"><rect width="5" height="5" fill="#000000"/></mask>')
    svg("svg-gradient-outside-defs-black", rect('fill="#ffffff"')
        + '<linearGradient id="g"><stop offset="0" stop-color="#000000"/></linearGradient>')
    svg("svg-text-black-tspan-white", '<text x="212" y="600" font-size="400" fill="#000000"><tspan fill="#ffffff">A</tspan></text>')
    svg("svg-marker-black", '<defs><marker id="m"><path d="M0 0L5 5" fill="#000000"/></marker></defs>'
        '<path d="M212 212L812 812" stroke="#ffffff" stroke-width="40" fill="none" marker-end="url(#m)"/>')

    # --- system presets as a layer's fill
    write(root, "preset-layer-system-dark", layers=layer(fill="system-dark"))
    write(root, "preset-layer-system-light-on-automatic", fill="automatic", layers=layer(fill="system-light"))
    write(root, "preset-layer-dark-system-dark", layers=layer(**{"fill-specializations": [entry(None, WHITE), entry("dark", "system-dark")]}))
    write(root, "preset-layer-system-light-and-dark", layers=layer(**{"fill-specializations": [entry(None, "system-light"), entry("dark", "system-dark")]}))

    # --- facet identifiers: svg-image-black (set 10) again, the same and under another name
    image_black = (rect('fill="#ffffff"') + '<image x="312" y="312" width="400" height="400" href="data:image/png;base64,'
                   'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAEElEQVR4nGNgYGD4D8UQBgAd9AP9yOH2qAAAAABJRU5ErkJggg=="/>')
    for name in ["svg-image-black", "facet-image-black-renamed"]:
        write(root, name, svgs={"shape.svg": (image_black, "")})

    # --- the flat icon, one effect at a time: blue, a white circle
    plain_group = {"translucency": {"enabled": False, "value": 0}}
    write(root, "flat-plain", group=plain_group, layers=layer(glass=False))
    write(root, "flat-glass", group=plain_group, layers=layer(glass=True))
    write(root, "flat-shadow", group={**plain_group, "shadow": {"kind": "neutral", "opacity": 0.5}}, layers=layer(glass=False))
    write(root, "flat-shadow-layer-color", group={**plain_group, "shadow": {"kind": "layer-color", "opacity": 0.5}},
          layers=layer(glass=False))
    write(root, "flat-translucency", group={"translucency": {"enabled": True, "value": 0.5}}, layers=layer(glass=False))
    write(root, "flat-blur", group={**plain_group, "blur-material": 0.5}, layers=layer(glass=False))
    write(root, "flat-default", group=GROUP, layers=layer())
    empty = {"shape.svg": ("", "")}
    for name, fill in [("blue", BLUE), ("gradient", {"linear-gradient": [p3(0, 0, 1), p3(1, 0, 0)]}),
                       ("automatic", "automatic"), ("none", None), ("auto-gradient", {"automatic-gradient": p3(0, 0, 1)})]:
        write(root, f"flat-background-{name}", svgs=empty, group=plain_group, layers=layer(glass=False), fill=fill)
    write(root, "flat-orange-square", svgs={"shape.svg": (rect('fill="#ff8000"'), "")}, group=plain_group, layers=layer(glass=False))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
