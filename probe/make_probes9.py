#!/usr/bin/env python3
"""Ninth probe set: set 8 showed that an unfilled SVG layer counts as light only when every color in it is light,
whatever its coverage or opacity. Which colors count: painted ones, or every one the file names?
svg-*    unfilled SVG layers on blue, a white square plus one dark element that paints nothing visible
color-*  how a color written in the SVG is read at the 0.85 boundary
ls-*, lf-*  "automatic" as a layer's own fill, on a black shape"""
import sys
from pathlib import Path
from make_probes import color
from make_probes8 import CIRCLE, SQUARE, write

WHITE = SQUARE.format('fill="#ffffff"')


def main(root):
    root.mkdir(parents=True)
    blue = {"solid": color("display-p3", 0, 0, 1, 1)}
    svg = lambda name, body: write(root, f"svg-{name}", body=body, fill=blue)
    svg("black-under-white", '<rect x="312" y="312" width="400" height="400" fill="#000000"/>' + WHITE)
    svg("black-over-white-tiny", WHITE + '<rect x="511" y="511" width="2" height="2" fill="#000000"/>')
    svg("black-outside", WHITE + '<rect x="2000" y="2000" width="100" height="100" fill="#000000"/>')
    svg("black-fill-opacity-0", WHITE + '<rect x="312" y="312" width="400" height="400" fill="#000000" fill-opacity="0"/>')
    svg("black-opacity-0", WHITE + '<rect x="312" y="312" width="400" height="400" fill="#000000" opacity="0"/>')
    svg("black-display-none", WHITE + '<rect x="312" y="312" width="400" height="400" fill="#000000" display="none"/>')
    svg("black-visibility-hidden", WHITE + '<rect x="312" y="312" width="400" height="400" fill="#000000" visibility="hidden"/>')
    svg("black-zero-size", WHITE + '<rect x="312" y="312" width="0" height="0" fill="#000000"/>')
    svg("black-empty-path", WHITE + '<path d="M 400 400" fill="#000000"/>')
    svg("black-in-defs", '<defs><rect id="r" x="312" y="312" width="400" height="400" fill="#000000"/></defs>' + WHITE)
    svg("black-gradient-unused", '<defs><linearGradient id="u"><stop offset="0" stop-color="#000000"/>'
        '<stop offset="1" stop-color="#000000"/></linearGradient></defs>' + WHITE)
    svg("black-stroke-width-0", SQUARE.format('fill="#ffffff" stroke="#000000" stroke-width="0"'))
    svg("black-stroke-none", SQUARE.format('fill="#ffffff" stroke="none"'))
    svg("black-stroke", SQUARE.format('fill="#ffffff" stroke="#000000" stroke-width="4"'))
    svg("black-clipped", '<defs><clipPath id="c"><rect x="0" y="0" width="1" height="1"/></clipPath></defs>' + WHITE
        + '<rect x="312" y="312" width="400" height="400" fill="#000000" clip-path="url(#c)"/>')
    svg("black-masked", '<defs><mask id="m"><rect x="0" y="0" width="1024" height="1024" fill="#000000"/></mask></defs>'
        + WHITE + '<rect x="312" y="312" width="400" height="400" fill="#000000" mask="url(#m)"/>')
    svg("black-stop-opacity-0", '<defs><linearGradient id="g" x1="212" y1="0" x2="812" y2="0" gradientUnits="userSpaceOnUse">'
        '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#000000" stop-opacity="0"/></linearGradient>'
        '</defs>' + SQUARE.format('fill="url(#g)"'))
    svg("black-stop-hidden", '<defs><linearGradient id="g" x1="212" y1="0" x2="812" y2="0" gradientUnits="userSpaceOnUse">'
        '<stop offset="0" stop-color="#000000"/><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#ffffff"/>'
        '</linearGradient></defs>' + SQUARE.format('fill="url(#g)"'))
    svg("radial-white-e0", '<defs><radialGradient id="g" cx="512" cy="512" r="300" gradientUnits="userSpaceOnUse">'
        '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#e0e0e0"/></radialGradient></defs>'
        + SQUARE.format('fill="url(#g)"'))
    svg("stroke-gradient-white-c0", '<defs><linearGradient id="g" x1="212" y1="0" x2="812" y2="0" gradientUnits="userSpaceOnUse">'
        '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#c0c0c0"/></linearGradient></defs>'
        + SQUARE.format('fill="#ffffff" stroke="url(#g)" stroke-width="8"'))
    svg("current-color-white", SQUARE.format('fill="currentColor" color="#ffffff"'))
    svg("rgba-black-0", WHITE + '<rect x="312" y="312" width="400" height="400" fill="rgba(0,0,0,0)"/>')
    svg("group-white-child-black", '<g fill="#ffffff"><rect x="212" y="212" width="600" height="600"/></g>'
        '<g fill="#000000"></g>')
    svg("white-on-black-group-fill", '<g fill="#000000"><rect x="212" y="212" width="600" height="600" fill="#ffffff"/></g>')
    for name, value in [("rgb-pct-0849", "rgb(84.9%,84.9%,84.9%)"), ("rgb-pct-0850", "rgb(85%,85%,85%)"),
                        ("rgb-pct-0851", "rgb(85.1%,85.1%,85.1%)"), ("rgb-2167", "rgb(216.7,216.7,216.7)"),
                        ("hsl-085", "hsl(0,0%,85%)"), ("p3-0849", "color(display-p3 0.849 0.849 0.849)"),
                        ("p3-0850", "color(display-p3 0.85 0.85 0.85)"), ("short-ddd", "#ddd"),
                        ("named-gainsboro", "gainsboro"), ("named-lightgray", "lightgray")]:
        write(root, f"color-{name}", body=SQUARE.format(f'fill="{value}"'), fill=blue)
    write(root, "ls-automatic-black-shape", body=CIRCLE.format("#000000"), fill=blue,
          layer={"fill-specializations": [{"value": "automatic"}]})
    write(root, "lf-automatic-black-shape", body=CIRCLE.format("#000000"), fill=blue, layer={"fill": "automatic"})
    write(root, "ls-light-explicit-orange", fill=blue,
          layer={"fill-specializations": [{"appearance": "light", "value": {"solid": color("display-p3", 1, 0.5, 0, 1)}}]})


if __name__ == "__main__":
    main(Path(sys.argv[1]))
