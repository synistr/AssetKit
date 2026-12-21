#!/usr/bin/env python3
"""Eighth probe set, for the two gaps left after x86sim/AssetKit#8:
ls-*     layers with fill-specializations of their own on blue: when do they give way to the background in dark?
sq-*     unfilled SVG layers of one color (a pixel-aligned square): which colors count as light?
split-*  two colors side by side in one SVG: is it the pixels' mean, and of what?
alpha-*  translucent SVG shapes: does alpha weigh the mean?
ring-*, small-*  thin or small shapes, mostly antialiased edge
grad-*   gradients inside the SVG"""
import json, struct, sys, zlib
from pathlib import Path
from make_probes import GROUP, color

SVG = '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{}</svg>'
CIRCLE = '<circle cx="512" cy="512" r="300" fill="{}"/>'
SQUARE = '<rect x="212" y="212" width="600" height="600" {}/>'


def write(root, name, body=CIRCLE.format("#ffffff"), fill=None, specs=None, layer=None, png=None):
    folder = root / f"{name}.icon"
    (folder / "Assets").mkdir(parents=True)
    if png is None:
        image = "shape.svg"
        (folder / "Assets" / image).write_text(SVG.format(body))
    else:
        image = "shape.png"
        (folder / "Assets" / image).write_bytes(png)
    doc = {"groups": [{"layers": [{"image-name": image, "name": "shape", **(layer or {})}], **GROUP}],
           "supported-platforms": {"squares": "shared"}}
    if fill is not None:
        doc["fill"] = fill
    if specs is not None:
        doc["fill-specializations"] = specs
    (folder / "icon.json").write_text(json.dumps(doc, indent=2))


def circle_png(value, size=1024, radius=300):
    """A hard-edged gray circle, RGBA."""
    rows = []
    for y in range(size):
        row = bytearray([0])
        for x in range(size):
            inside = (x + 0.5 - size / 2) ** 2 + (y + 0.5 - size / 2) ** 2 <= radius * radius
            row += bytes([value, value, value, 255]) if inside else bytes(4)
        rows.append(bytes(row))
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))


def split(left, right, fraction):
    """Two colors side by side in the 600 px square, the left one `fraction` of it."""
    w = round(600 * fraction)
    return (f'<rect x="212" y="212" width="{w}" height="600" fill="{left}"/>'
            f'<rect x="{212 + w}" y="212" width="{600 - w}" height="600" fill="{right}"/>')


def gradient(stops):
    stops = "".join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops)
    return (f'<defs><linearGradient id="g" x1="212" y1="0" x2="812" y2="0" gradientUnits="userSpaceOnUse">{stops}'
            f'</linearGradient></defs>' + SQUARE.format('fill="url(#g)"'))


def main(root):
    root.mkdir(parents=True)
    p3 = lambda r, g, b, a=1: color("display-p3", r, g, b, a)
    gray = lambda v, a=1: {"solid": p3(v, v, v, a)}
    blue, white, orange = {"solid": p3(0, 0, 1)}, gray(1), {"solid": p3(1, 0.5, 0)}
    dark = lambda value: {"appearance": "dark", "value": value}

    # --- a layer's own fill-specializations (white circle unless said)
    ls = lambda name, specs, **kw: write(root, f"ls-{name}", fill=kw.pop("fill", blue),
                                         layer={"fill-specializations": specs}, **kw)
    ls("gray-0849", [{"value": gray(0.849)}])
    ls("gray-0850", [{"value": gray(0.85)}])
    ls("red-0680", [{"value": {"solid": p3(1, 0.68, 0.68)}}])
    ls("red-0700", [{"value": {"solid": p3(1, 0.7, 0.7)}}])
    ls("srgb-gray-0849", [{"value": {"solid": color("srgb", 0.849, 0.849, 0.849, 1)}}])
    ls("srgb-gray-0850", [{"value": {"solid": color("srgb", 0.85, 0.85, 0.85, 1)}}])
    ls("grad-1000-0849", [{"value": {"linear-gradient": [p3(1, 1, 1), p3(0.849, 0.849, 0.849)]}}])
    ls("grad-0850-0850", [{"value": {"linear-gradient": [p3(0.85, 0.85, 0.85), p3(0.85, 0.85, 0.85)]}}])
    ls("light-explicit-white", [{"appearance": "light", "value": white}])
    ls("orange-light-white", [{"value": orange}, {"appearance": "light", "value": white}])
    ls("white-light-orange", [{"value": white}, {"appearance": "light", "value": orange}])
    ls("white-tinted-orange", [{"value": white}, {"appearance": "tinted", "value": orange}])
    ls("gray-0849-dark-automatic", [{"value": gray(0.849)}, dark("automatic")])
    ls("white-dark-clear", [{"value": white}, dark({"solid": p3(0, 0, 0, 0)})])
    ls("orange-dark-white", [{"value": orange}, dark(white)])
    ls("black-shape-white", [{"value": white}], body=CIRCLE.format("#000000"))
    ls("white-alpha-0500", [{"value": gray(1, 0.5)}])
    ls("white-on-half-red", [{"value": white}], fill={"solid": p3(0.9, 0.1, 0.1, 0.5)})
    ls("white-on-gradient", [{"value": white}], fill={"linear-gradient": [p3(0, 0, 1), p3(1, 0, 0)]})
    ls("white-no-background", [{"value": white}], fill=None)
    ls("white-on-black", [{"value": white}], fill=gray(0))
    write(root, "ls-white-own-dark-background", specs=[{"value": blue}, dark({"solid": p3(1, 0, 0)})],
          layer={"fill-specializations": [{"value": white}]})
    ls("system-light", [{"value": "system-light"}])
    ls("automatic", [{"value": "automatic"}])
    ls("empty", [])
    write(root, "lf-system-light", fill=blue, layer={"fill": "system-light"})
    write(root, "lf-automatic", fill=blue, layer={"fill": "automatic"})
    white_png, gray_png = circle_png(255), circle_png(216)
    ls("png-white", [{"value": white}], png=white_png)
    ls("png-gray-0849", [{"value": gray(0.849)}], png=white_png)
    write(root, "png-gray-d8-unfilled", fill=blue, png=gray_png)

    # --- unfilled SVG layers on blue
    sq = lambda name, attrs: write(root, f"sq-{name}", body=SQUARE.format(attrs), fill=blue)
    for hex_ in ["d8d8d8", "d9d9d9", "ffb4b4", "ffb8b8", "ffbaba", "ffbcbc", "ffc0c0", "ffffa4", "ffffa8", "ffffaa",
                 "ffffb2", "b6b6ff", "b8b8ff", "bcbcff", "acffac", "aeffae", "b2ffb2", "9cffff", "9effff", "a2ffff"]:
        sq(hex_, f'fill="#{hex_}"')
    sq("white-named", 'fill="white"')
    sq("white-style", 'style="fill:#ffffff"')
    sq("default-fill", "")
    for name, left, right, fraction in [
        ("white-black-050", "#ffffff", "#000000", 0.5), ("white-black-080", "#ffffff", "#000000", 0.8),
        ("white-black-090", "#ffffff", "#000000", 0.9), ("white-black-095", "#ffffff", "#000000", 0.95),
        ("white-black-097", "#ffffff", "#000000", 0.97), ("white-d0-050", "#ffffff", "#d0d0d0", 0.5),
        ("white-b0-050", "#ffffff", "#b0b0b0", 0.5), ("white-b0-060", "#ffffff", "#b0b0b0", 0.6),
        ("yellow-cyan-050", "#ffff8c", "#8cffff", 0.5), ("black-white-010", "#000000", "#ffffff", 0.1)]:
        write(root, f"split-{name}", body=split(left, right, fraction), fill=blue)
    write(root, "over-white-under-black", body=SQUARE.format('fill="#ffffff"') + SQUARE.format('fill="#000000"'), fill=blue)
    write(root, "over-black-under-white", body=SQUARE.format('fill="#000000"') + SQUARE.format('fill="#ffffff"'), fill=blue)
    for name, attrs in [("white-0500", 'fill="#ffffff" fill-opacity="0.5"'), ("white-0200", 'fill="#ffffff" fill-opacity="0.2"'),
                        ("d9-0500", 'fill="#d9d9d9" fill-opacity="0.5"'), ("white-group-0500", None)]:
        body = (SQUARE.format(attrs) if attrs else '<g opacity="0.5">' + SQUARE.format('fill="#ffffff"') + "</g>")
        write(root, f"alpha-{name}", body=body, fill=blue)
    for opacity in ["0.02", "0.1", "0.15", "0.2"]:
        body = (f'<rect x="212" y="212" width="300" height="600" fill="#ffffff"/>'
                f'<rect x="512" y="212" width="300" height="600" fill="#000000" fill-opacity="{opacity}"/>')
        write(root, f"alpha-mix-black-{opacity.replace('.', '')}", body=body, fill=blue)
    ring = lambda c, w: f'<circle cx="512" cy="512" r="300" fill="none" stroke="{c}" stroke-width="{w}"/>'
    write(root, "ring-white-4", body=ring("#ffffff", 4), fill=blue)
    write(root, "ring-dadada-4", body=ring("#dadada", 4), fill=blue)
    write(root, "ring-dadada-40", body=ring("#dadada", 40), fill=blue)
    write(root, "small-d9d9d9", body='<circle cx="512" cy="512" r="12" fill="#d9d9d9"/>', fill=blue)
    write(root, "small-dadada", body='<circle cx="512" cy="512" r="12" fill="#dadada"/>', fill=blue)
    for name, stops in [("white-black", [(0, "#ffffff"), (1, "#000000")]), ("white-c0", [(0, "#ffffff"), (1, "#c0c0c0")]),
                        ("white-b0", [(0, "#ffffff"), (1, "#b0b0b0")]), ("c0-white", [(0, "#c0c0c0"), (1, "#ffffff")]),
                        ("white-08-black", [(0, "#ffffff"), (0.8, "#ffffff"), (1, "#000000")]),
                        ("black-02-white", [(0, "#000000"), (0.2, "#ffffff"), (1, "#ffffff")]),
                        ("e0-f0", [(0, "#e0e0e0"), (1, "#f0f0f0")])]:
        write(root, f"grad-{name}", body=gradient(stops), fill=blue)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
