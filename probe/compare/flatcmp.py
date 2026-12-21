#!/usr/bin/env python3
"""flatcmp.py A B [SET...]: mean flat-image difference against Apple of two AssetKit builds, A and B, whose catalogs
are in ak/A-SET and ak/B-SET (Apple's in the SETS folders below, relative to this script). Prints each probe whose
mean changed by more than 0.05, then the means per appearance."""
import operator, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from flatdiff import flats

W = Path(__file__).parent
SETS = {"all": "apple/all", "set12": "apple/set12", "set13": "apple/run13/out", "set14": "apple/run14/out",
        "set15": "apple/run15/out", "set16": "apple/run16/out", "set17": "apple/run17/out"}


def mean(x, y):
    return sum(map(abs, map(operator.sub, x, y))) / len(x)


a_name, b_name = sys.argv[1], sys.argv[2]
sets = sys.argv[3:] or list(SETS)
totals = {}
for s in sets:
    apple_dir, a_dir, b_dir = W / SETS[s], W / "ak" / f"{a_name}-{s}", W / "ak" / f"{b_name}-{s}"
    if not a_dir.exists() or not b_dir.exists():
        continue
    for probe in sorted(p.name for p in apple_dir.iterdir() if (p / "Assets.car").exists()):
        try:
            ap = flats(apple_dir / probe / "Assets.car")
            fa = flats(a_dir / probe / "Assets.car")
            fb = flats(b_dir / probe / "Assets.car")
        except Exception:
            continue
        for app, img in ap.items():
            if app not in fa or app not in fb or len(fa[app]) != len(img) or len(fb[app]) != len(img):
                continue
            ma, mb = mean(img, fa[app]), mean(img, fb[app])
            key = app.replace("UIAppearance", "").replace("ISAppearance", "")
            t = totals.setdefault(key, [0, 0.0, 0.0])
            t[0] += 1; t[1] += ma; t[2] += mb
            if abs(ma - mb) > 0.05:
                print(f"{s:6s} {probe:40s} {key:9s} {ma:6.2f} -> {mb:6.2f}")
for k, (n, ta, tb) in totals.items():
    print(f"{k}: {n} images, mean {ta / n:.3f} -> {tb / n:.3f}")
