#!/usr/bin/env python3
"""column.py CAR APPEARANCE X Y0 Y1 STEP: R,G,B,A of the flat icon along a column."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from flatdiff import flats
cars = sys.argv[1].split(",")
app, x, y0, y1, step = sys.argv[2], *map(int, sys.argv[3:7])
imgs = [flats(Path(c))[app] for c in cars]
for y in range(y0, y1, step):
    i = (y * 1024 + x) * 4
    print(y, "  ".join(f"{img[i+2]:3d},{img[i+1]:3d},{img[i]:3d}" for img in imgs))
