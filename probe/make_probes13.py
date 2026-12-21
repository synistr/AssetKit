#!/usr/bin/env python3
"""Thirteenth probe set:
css-*, svg-*  the SVG reader's precedence and the elements set 12 left open (unfilled SVG layers on blue)
dark-*   which dark entries keep a white layer from giving way
lag-*    a layer's own automatic-gradient fill
digits-* colors written with more than three decimals, at both boundaries"""
import sys
from pathlib import Path
from make_probes import color
from make_probes8 import SQUARE, CIRCLE
from make_probes12 import write, BLUE, WHITE, ORANGE, p3


def main(root):
    root.mkdir(parents=True)
    entry = lambda appearance, value: ({"appearance": appearance} if appearance else {}) | {"value": value}
    rect = lambda attrs: SQUARE.format(attrs)

    def svg(name, body, attrs=""):
        write(root, name, svgs={"shape.svg": (body, attrs)})
    svg("css-id-before-tag", "<style>#r{fill:#000000} rect{fill:#ffffff}</style>" + rect('id="r"'))
    svg("css-tag-before-id", "<style>rect{fill:#000000} #r{fill:#ffffff}</style>" + rect('id="r"'))
    svg("css-class-before-id", "<style>.a{fill:#ffffff} #r{fill:#000000}</style>" + rect('class="a" id="r"'))
    svg("css-descendant-unmatched", "<style>.a{fill:#ffffff} h .a{fill:#000000}</style>" + rect('class="a"'))
    svg("css-descendant-tag", "<style>g rect{fill:#ffffff}</style><g>" + rect("") + "</g>")
    svg("css-tag-class", "<style>rect.a{fill:#ffffff}</style>" + rect('class="a"'))
    svg("css-list", "<style>.b, .a{fill:#ffffff}</style>" + rect('class="a"'))
    svg("css-classes-rule-order", "<style>.b{fill:#000000} .a{fill:#ffffff}</style>" + rect('class="a b"'))
    svg("css-classes-attr-order", "<style>.a{fill:#ffffff} .b{fill:#000000}</style>" + rect('class="b a"'))
    svg("css-two-sheets-later-black", "<style>.a{fill:#ffffff}</style><style>.a{fill:#000000}</style>" + rect('class="a"'))
    svg("css-stroke-class-black", "<style>.s{stroke:#000000}</style>" + rect('fill="#ffffff" class="s"'))
    svg("css-stop-class-black", "<style>.k{stop-color:#000000}</style><defs><linearGradient id=\"g\">"
        "<stop offset=\"0\" stop-color=\"#ffffff\" class=\"k\"/></linearGradient></defs>" + rect('fill="url(#g)"'))
    svg("svg-tspan-black", '<text x="212" y="600" font-size="400" fill="#ffffff"><tspan fill="#000000">A</tspan></text>')
    svg("svg-switch-black", rect('fill="#ffffff"') + '<switch><rect x="312" y="312" width="400" height="400"/></switch>')
    svg("svg-symbol-in-defs-black", rect('fill="#ffffff"') + '<defs><symbol id="s"><rect width="5" height="5"/></symbol></defs>')
    svg("svg-use-of-symbol-in-defs", rect('fill="#ffffff"') + '<defs><symbol id="s"><rect width="5" height="5"/></symbol></defs>'
        '<use href="#s"/>')
    svg("svg-g-display-none-in-a", rect('fill="#ffffff"') + '<a><g><rect width="5" height="5"/></g></a>')
    svg("svg-use-in-a", rect('fill="#ffffff"') + '<defs><rect id="d" width="5" height="5"/></defs><a><use href="#d"/></a>')

    layer = lambda **keys: [{"image-name": "shape.svg", "name": "shape", **keys}]
    for name, keys in [("opacity-same", {"opacity-specializations": [entry(None, 1), entry("dark", 1)]}),
                       ("opacity-tinted", {"opacity-specializations": [entry(None, 1), entry("tinted", 0.5)]}),
                       ("blend-same", {"blend-mode-specializations": [entry(None, "normal"), entry("dark", "normal")]}),
                       ("fill-automatic-opacity-dark", {"fill-specializations": [entry(None, WHITE), entry("dark", "automatic")],
                                                        "opacity-specializations": [entry(None, 1), entry("dark", 0.8)]}),
                       ("glass-dark", {"glass-specializations": [entry(None, True), entry("dark", False)]}),
                       ("hidden-dark", {"hidden-specializations": [entry(None, False), entry("dark", False)]})]:
        write(root, f"dark-{name}", layers=layer(**keys))
    two = {"shape.svg": (CIRCLE.format("#ffffff"), ""), "other.svg": (CIRCLE.format("#ffffff"), "")}
    write(root, "dark-image-same", svgs=two, layers=[{"image-name-specializations": [entry(None, "shape.svg"), entry("dark", "shape.svg")], "name": "shape"}])
    write(root, "dark-image-other-white", svgs=two, layers=[{"image-name-specializations": [entry(None, "shape.svg"), entry("dark", "other.svg")], "name": "shape"}])
    write(root, "dark-group-blur", group={"translucency": {"enabled": True, "value": 0.5},
                                          "blur-material-specializations": [entry(None, 0.3), entry("dark", 0.6)]})
    write(root, "dark-group-shadow", group={"translucency": {"enabled": True, "value": 0.5},
                                            "shadow-specializations": [entry(None, {"kind": "neutral", "opacity": 0.5}),
                                                                       entry("dark", {"kind": "neutral", "opacity": 0.2})]})

    auto = lambda r, g, b, a=1: {"automatic-gradient": p3(r, g, b, a)}
    write(root, "lag-white", layers=layer(fill=auto(1, 1, 1)))
    write(root, "lag-orange", layers=layer(fill=auto(1, 0.5, 0)))
    write(root, "lag-gray-0849", layers=layer(fill=auto(0.849, 0.849, 0.849)))
    write(root, "lag-gray-0850", layers=layer(fill=auto(0.85, 0.85, 0.85)))
    write(root, "lag-white-half", layers=layer(fill=auto(1, 1, 1, 0.5)))
    write(root, "lag-white-on-gradient", fill={"linear-gradient": [p3(0, 0, 1), p3(1, 0, 0)]}, layers=layer(fill=auto(1, 1, 1)))
    write(root, "lag-specs-white-dark-orange", layers=layer(**{"fill-specializations": [entry(None, auto(1, 1, 1)), entry("dark", auto(1, 0.5, 0))]}))
    write(root, "lag-on-autogradient-bg", fill=auto(0, 0, 1), layers=layer(fill=auto(1, 1, 1)))

    for v in ["0.19950", "0.19960", "0.19990", "0.19996", "0.20004"]:
        write(root, f"digits-dark-{v[2:]}", fill={"solid": f"display-p3:{v},{v},{v},1.00000"})
    for v in ["0.84950", "0.84990", "0.84996", "0.85004"]:
        write(root, f"digits-light-{v[2:]}", layers=layer(fill={"solid": f"display-p3:{v},{v},{v},1.00000"}))
        write(root, f"digits-srgb-light-{v[2:]}", layers=layer(fill={"solid": f"srgb:{v},{v},{v},1.00000"}))
    write(root, "digits-two-colors", layers=layer(fill={"solid": "display-p3:0.84996,0.84996,0.84996,1.00000"}),
          fill={"solid": "display-p3:0.00004,0.00004,1.00000,1.00000"})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
