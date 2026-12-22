"""Generate edge arithmetic inputs solely from the three synthetic polygon SVGs."""
from pathlib import Path
import math
import re
import struct
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent
CASES = [
    ('edge-wedge', (317, 439), (410, 489)),
    ('edge-joint', (212, 212), (412, 594)),
    ('edge-joint', (212, 212), (414, 531)),
    ('edge-tip', (14, 217), (122, 475)),
]


def polygon(name, origin):
    svg = ET.parse(ROOT / 'diagnostic' / (name + '.icon') / 'Assets/shape.svg')
    path = svg.find('{http://www.w3.org/2000/svg}path').get('d')
    for chain in path.strip().split('Z'):
        if not chain.strip():
            continue
        coords = list(map(float, re.findall(r'[-.0-9]+', chain)))
        points = [(x-origin[0], y-origin[1]) for x, y in zip(coords[::2], coords[1::2])]
        yield from zip(points, points[1:] + points[:1])


def samples():
    # Keep one unshifted copy first. Additional translations expose evaluation order.
    shifts = [(0, 0), (0.5, 0.5), (-0.5, -0.5), (1, 1), (-1, -1), (32, 0), (0, 32),
              (128, 128), (-64, -64), (256, -128), (0, 512), (512, 0)]
    index = 0
    for sx, sy in shifts:
        for name, origin, point in CASES:
            edges = list(polygon(name, origin))
            for dy, dx in [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]:
                x = point[0] - origin[0] + dx
                y = point[1] - origin[1] + dy
                start = index
                for (u, v), (s, t) in edges:
                    if v == t or min(u, s) >= x+1 or max(v, t) <= y or min(v, t) >= y+1:
                        continue
                    assert all(map(math.isfinite, (u, v, s, t)))
                    yield (u+sx, v+sy, s+sx, t+sy, x+sx, y+sy, start, index)
                    index += 1
    assert 0 < index <= 256 * 64


if __name__ == '__main__':
    data = b''.join(struct.pack('<8f', *row) for row in samples())
    (ROOT / 'witness.bin').write_bytes(data)
    print(len(data)//32, 'polygon contributions')
