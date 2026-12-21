"""Measure cumulative RGB error and pixel tolerances across one or more Apple/AssetKit folder pairs."""
import argparse
import collections
import ctypes
from pathlib import Path
import re
from flatdiff import flats

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--match", default="", help="match probe names by regular expression")
parser.add_argument("pairs", type=Path, nargs="+", help="APPLE ASSETKIT [APPLE ASSETKIT ...]")
args = parser.parse_args()
if len(args.pairs) % 2:
    parser.error("supply one AssetKit folder for each Apple folder")
match = re.compile(args.match).search
measure = ctypes.CDLL(str(Path(__file__).with_name("pixelstats.so"))).measure
measure.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_uint64)]
measure.restype = None
stats = collections.defaultdict(lambda: [0] * 6)
for apple_dir, other_dir in zip(args.pairs[::2], args.pairs[1::2]):
    for path in sorted(apple_dir.glob("*/Assets.car")):
        name = path.parent.name
        if not match(name):
            continue
        apple, other = flats(path), flats(other_dir / name / "Assets.car")
        assert len(apple) == 3 and apple.keys() == other.keys(), path
        for key, pixels in apple.items():
            n = len(pixels)
            assert n == len(other[key]) == 1024 * 1024 * 4, path
            totals = (ctypes.c_uint64 * 4)()
            measure(pixels, other[key], n, totals)
            for label in [key, "Total"]:
                stats[label] = [a + b for a, b in zip(stats[label], [1, n // 4, *totals])]
for key, (images, count, error, same, one, two) in stats.items():
    print(f"{key:22s} {images:4d} images  RGB {error/(3*count):.4f}  "
          f"exact {same/count:.2%}  within one {one/count:.2%}  within two {two/count:.2%}")
