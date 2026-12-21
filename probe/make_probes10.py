#!/usr/bin/env python3
"""Tenth probe set: the SVG constructs exported files use, for the light-shape rule of set 9 (every color the
SVG paints must be light), and the alpha a layer passes on, for comparing whole catalogs.
svg-*    unfilled SVG layers on blue
alpha-*  a white layer giving way on backgrounds with alpha or automatic gradients"""
import sys
from pathlib import Path
from make_probes import color
from make_probes8 import SQUARE, write

DOC = '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1024" height="1024" viewBox="0 0 1024 1024"{}>{}</svg>'
WHITE = SQUARE.format('fill="#ffffff"')
INNER = '<rect x="312" y="312" width="400" height="400" {}/>'
# a 2x2 black PNG
PNG = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAEElEQVR4nGNgYGD4D8UQBgAd9AP9yOH2qAAAAABJRU5ErkJggg=="


def main(root):
    root.mkdir(parents=True)
    p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
    blue = {"solid": p3(0, 0, 1)}

    def svg(name, body, root_attrs=""):
        write(root, f"svg-{name}", body="", fill=blue)
        (root / f"svg-{name}.icon" / "Assets" / "shape.svg").write_text(DOC.format(root_attrs, body))

    svg("style-class-white", '<style>.a{fill:#ffffff}</style>' + SQUARE.format('class="a"'))
    svg("style-class-black-unused", '<style>.b{fill:#000000}</style>' + WHITE)
    svg("style-class-black-over-attr", '<style>.a{fill:#000000}</style>' + SQUARE.format('class="a" fill="#ffffff"'))
    svg("style-attr-over-attr", SQUARE.format('fill="#000000" style="fill:#ffffff"'))
    svg("style-tag-white", '<style>rect{fill:#ffffff}</style>' + SQUARE.format(""))
    svg("style-id-white", '<style>#r{fill:#ffffff}</style>' + SQUARE.format('id="r"'))
    svg("style-cdata-white", '<style><![CDATA[ .a { fill: #ffffff; } ]]></style>' + SQUARE.format('class="a"'))
    svg("root-fill-white", SQUARE.format(""), ' fill="#ffffff"')
    svg("use-black", WHITE + '<defs><rect id="d" x="312" y="312" width="400" height="400" fill="#000000"/></defs>'
        '<use href="#d"/>')
    svg("use-white-only", '<defs><rect id="w" x="212" y="212" width="600" height="600" fill="#ffffff"/></defs><use href="#w"/>')
    svg("use-xlink-black", WHITE + '<defs><rect id="d" x="312" y="312" width="400" height="400" fill="#000000"/></defs>'
        '<use xlink:href="#d"/>')
    svg("use-inherits-white", '<defs><rect id="d" x="212" y="212" width="600" height="600"/></defs><use href="#d" fill="#ffffff"/>')
    svg("symbol-black-unused", WHITE + '<symbol id="s"><rect width="10" height="10" fill="#000000"/></symbol>')
    svg("symbol-black-used", WHITE + '<symbol id="s"><rect width="10" height="10" fill="#000000"/></symbol><use href="#s"/>')
    svg("gradient-href-black", '<defs><linearGradient id="a"><stop offset="0" stop-color="#000000"/>'
        '<stop offset="1" stop-color="#000000"/></linearGradient><linearGradient id="b" href="#a"/></defs>'
        + SQUARE.format('fill="url(#b)"'))
    svg("gradient-href-own-white", '<defs><linearGradient id="a"><stop offset="0" stop-color="#000000"/>'
        '<stop offset="1" stop-color="#000000"/></linearGradient><linearGradient id="b" href="#a">'
        '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#ffffff"/></linearGradient></defs>'
        + SQUARE.format('fill="url(#b)"'))
    svg("gradient-no-stops", '<defs><linearGradient id="g"/></defs>' + WHITE + INNER.format('fill="url(#g)"'))
    svg("gradient-stop-default", '<defs><linearGradient id="g"><stop offset="0"/><stop offset="1" stop-color="#ffffff"/>'
        '</linearGradient></defs>' + SQUARE.format('fill="url(#g)"'))
    svg("gradient-stop-style", '<defs><linearGradient id="g"><stop offset="0" style="stop-color:#ffffff"/>'
        '<stop offset="1" style="stop-color:#ffffff"/></linearGradient></defs>' + SQUARE.format('fill="url(#g)"'))
    svg("url-missing", WHITE + INNER.format('fill="url(#missing)"'))
    svg("url-missing-fallback-white", WHITE + INNER.format('fill="url(#missing) #ffffff"'))
    svg("pattern-black", '<defs><pattern id="p" width="10" height="10" patternUnits="userSpaceOnUse">'
        '<rect width="5" height="5" fill="#000000"/></pattern></defs>' + WHITE + INNER.format('fill="url(#p)"'))
    svg("text-white", '<text x="212" y="600" font-size="400" fill="#ffffff">A</text>')
    svg("text-black", WHITE + '<text x="312" y="600" font-size="200" fill="#000000">A</text>')
    svg("image-black", WHITE + f'<image x="312" y="312" width="400" height="400" href="{PNG}"/>')
    svg("empty", "")
    svg("only-fill-none", SQUARE.format('fill="none"'))
    svg("transparent", WHITE + INNER.format('fill="transparent"'))
    svg("current-color-default", WHITE + INNER.format('fill="currentColor"'))
    svg("current-color-group", '<g color="#ffffff">' + SQUARE.format('fill="currentColor"') + "</g>")
    svg("group-stroke-black", '<g stroke="#000000">' + WHITE + "</g>")
    svg("group-display-none-black", WHITE + '<g display="none">' + INNER.format('fill="#000000"') + "</g>")
    svg("line-white-stroke", '<line x1="212" y1="512" x2="812" y2="512" stroke="#ffffff" stroke-width="40"/>')
    svg("polyline-white-stroke", '<polyline points="212,212 812,512 212,812" stroke="#ffffff" stroke-width="40"/>')
    svg("mask-content-black", '<defs><mask id="m"><rect width="1024" height="1024" fill="#000000"/></mask></defs>'
        + SQUARE.format('fill="#ffffff" mask="url(#m)"'))
    svg("clip-content-black", '<defs><clipPath id="c"><rect x="212" y="212" width="600" height="600" fill="#000000"/>'
        '</clipPath></defs>' + SQUARE.format('fill="#ffffff" clip-path="url(#c)"'))
    svg("fill-inherit", '<g fill="#ffffff">' + SQUARE.format('fill="inherit"') + "</g>")
    svg("upper-hex", SQUARE.format('fill="#FFFFFF"'))
    svg("upper-named", SQUARE.format('fill="WHITE"'))
    svg("rgb-spaces", SQUARE.format('fill="rgb(255 255 255)"'))
    svg("hex8-white-0", SQUARE.format('fill="#ffffff00"'))
    svg("p3-tint-085", SQUARE.format('fill="color(display-p3 1 0.7 0.7)"'))
    svg("p3-tint-084", SQUARE.format('fill="color(display-p3 1 0.68 0.68)"'))
    svg("hsl-green-085", SQUARE.format('fill="hsl(120,100%,85%)"'))

    white, half_white = {"solid": p3(1, 1, 1)}, {"solid": p3(1, 1, 1, 0.5)}
    half_red, auto_blue = {"solid": p3(0.9, 0.1, 0.1, 0.5)}, {"automatic-gradient": p3(0, 0, 1)}
    gradient = {"linear-gradient": [p3(0, 0, 1), p3(1, 0, 0)]}
    for name, fill, layer in [
        ("white-on-blue", blue, white), ("half-white-on-blue", blue, half_white),
        ("white-on-half-red", half_red, white), ("half-white-on-half-red", half_red, half_white),
        ("none-on-half-red", half_red, None), ("white-on-gradient", gradient, white),
        ("half-white-on-gradient", gradient, half_white),
        ("white-on-half-gradient", {"linear-gradient": [p3(0, 0, 1, 0.5), p3(1, 0, 0, 0.5)]}, white),
        ("white-on-autogradient", auto_blue, white), ("half-white-on-autogradient", auto_blue, half_white),
        ("white-on-half-autogradient", {"automatic-gradient": p3(0, 0, 1, 0.5)}, white),
        ("none-on-autogradient", auto_blue, None),
        ("gradient-half-on-blue", blue, {"linear-gradient": [p3(1, 1, 1, 0.5), p3(0.9, 0.9, 0.9, 0.25)]}),
        ("specs-half-white-on-blue", blue, None),
    ]:
        layer_keys = {"fill": layer} if layer else {}
        if name.startswith("specs-"):
            layer_keys = {"fill-specializations": [{"value": half_white}]}
        write(root, f"alpha-{name}", fill=fill, layer=layer_keys)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
