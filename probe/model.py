#!/usr/bin/env python3
"""A model of AssetKit's isDark (same arithmetic), checked against what Apple's actool 27.3 wrote for the
probes: results/runN.txt is the output of dump.py for the icons of make_probesN.py."""
import json, re, struct, subprocess, sys, shutil
from pathlib import Path

f32 = lambda x: struct.unpack("f", struct.pack("f", x))[0]
M = [0.82259286, 0.17753395, 0, 0.03319952, 0.96678355, 0, 0.01708535, 0.07239572, 0.91030145]


def to_linear(c):
    a = abs(c)
    v = f32(a / 12.92) if a <= f32(0.04045) else f32(f32(f32(a + f32(0.055)) / f32(1.055)) ** 2.4)
    return -v if c < 0 else v


def to_gamma(c):
    a = abs(c)
    v = f32(a * 12.92) if a <= f32(0.0031308) else f32(f32(f32(1.055) * f32(a ** f32(1 / 2.4))) - f32(0.055))
    return -v if c < 0 else v


def parse(s):
    space, rest = s.split(":", 1)
    vals = [round(float(x) * 1000) / 1000 for x in rest.split(",")]
    if (space, len(vals)) in (("srgb", 4), ("display-p3", 4), ("gray", 2)):
        return space, vals
    return None


def p3(color):
    space, vals = color
    c = [f32(v) for v in vals]
    if space == "gray":
        return c[0], c[0], c[0]
    if space == "display-p3":
        return c[0], c[1], c[2]
    l = [to_linear(x) for x in c[:3]]
    return tuple(to_gamma(f32(f32(f32(M[3 * i] * l[0]) + f32(M[3 * i + 1] * l[1])) + f32(M[3 * i + 2] * l[2]))) for i in range(3))


def lightness(color):
    """Double arithmetic on the parsed components for Display P3; other spaces through AssetKit's float32
    conversion (a gray as the sRGB gray), then widened."""
    space, vals = color
    if space == "display-p3":
        c = vals[:3]
    elif space == "gray":
        c = p3(("srgb", [vals[0], vals[0], vals[0], 1]))
    else:
        c = p3(color)
    return (max(c) + min(c)) / 2


def is_dark(fill):
    """fill: the icon.json value. None when AssetKit does not read the fill."""
    if "solid" in fill or "automatic-gradient" in fill:
        color = parse(fill.get("solid") or fill["automatic-gradient"])
        return None if color is None else lightness(color) < 0.2
    stops = [parse(s) for s in fill["linear-gradient"]]
    if None in stops:
        return None
    return (lightness(stops[0]) + lightness(stops[1])) / 2 < 0.2


def apple(results):
    out = {}
    for block in re.split(r"\n(?=\S)", Path(results).read_text().strip()):
        lines = block.splitlines()
        fills = [re.search(r"layer fill (.*?) \| 0x3fc", l).group(1) for l in lines
                 if "UIAppearanceDark" in l and " group " in l]
        out[lines[0]] = fills
    return out


def main():
    here = Path(__file__).resolve().parent
    total = bad = skipped = 0
    for run, script in [(1, "make_probes.py"), (2, "make_probes2.py"), (3, "make_probes3.py"), (4, "make_probes4.py")]:
        tmp = here / f"model-tmp-{run}"
        shutil.rmtree(tmp, ignore_errors=True)
        subprocess.run([sys.executable, str(here / script), str(tmp)], check=True, cwd=here)
        got = apple(here / f"results/run{run}.txt")
        for icon in sorted(tmp.glob("*.icon")):
            name = icon.stem
            doc = json.loads((icon / "icon.json").read_text())
            layer = doc["groups"][0]["layers"][0]
            shape = (icon / "Assets/circle.svg").read_text()
            fill = doc.get("fill")
            # only a white layer without a fill of its own, on a background AssetKit reads, that actool compiled
            if "fill" in layer or "#ffffff" not in shape or not isinstance(fill, dict) or not got.get(name):
                skipped += 1; continue
            dark = is_dark(fill)
            if dark is None:
                skipped += 1; continue
            took = got[name][0] != "none"
            total += 1
            if dark == took:
                bad += 1
                print(f"  run {run} {name}: model dark={dark}, actool {'gives the layer the fill' if took else 'leaves the layer'}")
        shutil.rmtree(tmp, ignore_errors=True)
    print(f"{total} probes with a white layer on a plain background, {bad} differ from actool, {skipped} others not modelled")


if __name__ == "__main__":
    main()
