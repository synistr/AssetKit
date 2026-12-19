#!/usr/bin/env python3
"""A model of AssetKit's rule for a dark layer with a plain fill of its own (automaticDarkFill with isLight, same
arithmetic), checked against what Apple's actool 27.3 wrote for the probes of sets 3, 5, 6 and 7. Extended colors
count as read (x86sim/AssetKit#5); a layer's automatic gradient is not read and goes by the shape, as in AssetKit."""
import json, re, shutil, subprocess, sys
from pathlib import Path
import model as M

SETS = {3: "make_probes3.py", 5: "make_probes5.py", 6: "make_probes6.py", 7: "make_probes7.py"}


def parse(s):
    space, rest = s.split(":", 1)
    vals = [round(float(x) * 1000) / 1000 for x in rest.split(",")]
    return {"extended-srgb": "srgb", "extended-gray": "gray"}.get(space, space), vals


def light(color):
    return M.lightness(color) >= (0.85 if color[0] == "display-p3" else 0.8499)


def is_light(fill):
    """None: a fill AssetKit does not read."""
    if "solid" in fill:
        return light(parse(fill["solid"]))
    if "linear-gradient" in fill:
        return all(light(parse(s)) for s in fill["linear-gradient"])
    return None


def gives_way(icon):
    layer = icon["groups"][0]["layers"][0]
    specs = icon.get("fill-specializations", [])
    if any(e.get("appearance") == "dark" and e["value"] != "automatic" for e in specs):
        return False
    if is_light(layer["fill"]) is False:
        return False
    background = icon.get("fill") or next((e["value"] for e in specs if "appearance" not in e), None)
    if isinstance(background, dict):
        if "solid" in background and parse(background["solid"])[1][-1] == 0:
            return False
        return not M.is_dark(background)
    return True


def actool(results):
    out = {}
    for block in re.split(r"\n(?=\S)", Path(results).read_text().strip()):
        lines = block.splitlines()
        fills = {}
        for line in lines[1:]:
            m = re.match(r"\s+(\S+)\s+group \S+: layer fill (.*?) \| ", line)
            if m:
                fills[m.group(1)] = m.group(2)
        if "UIAppearanceDark" in fills:
            out[lines[0]] = fills["UIAppearanceDark"] != fills["UIAppearanceLight"]
    return out


def main():
    here = Path(__file__).resolve().parent
    total = bad = 0
    for run, script in SETS.items():
        tmp = here / f"model-tmp-{run}"
        shutil.rmtree(tmp, ignore_errors=True)
        subprocess.run([sys.executable, str(here / script), str(tmp)], check=True)
        apple = actool(here / "results" / f"run{run}.txt")
        for icon in sorted(tmp.glob("*.icon")):
            data = json.loads((icon / "icon.json").read_text())
            if "fill" not in data["groups"][0]["layers"][0] or icon.stem not in apple:
                continue
            total += 1
            if gives_way(data) != apple[icon.stem]:
                bad += 1
                print(f"  run {run} {icon.stem}: model {'gives way' if gives_way(data) else 'stays'}, "
                      f"actool {'gives way' if apple[icon.stem] else 'stays'}")
        shutil.rmtree(tmp)
    print(f"{total} probes with a plain layer fill, {bad} differ from actool")


if __name__ == "__main__":
    main()
