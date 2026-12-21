"""Check the linear sRGB -> Display P3 matrix against the Core Graphics samples from colors.swift."""
from pathlib import Path

# Red and green columns follow the sRGB primary probes near black, where both transfer curves
# are linear. Each row sums to one. The green channel of a pure blue clips to zero.
matrix = (
    (0.82242610, 0.17755701, 0.00001689),
    (0.03321983, 0.96679823, -0.00001806),
    (0.01707418, 0.07237479, 0.91055103),
)


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def gamma(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


errors = []
for sample in (Path(__file__).parent.parent / "results/colors17.txt").read_text().splitlines():
    r, g, b, *out = map(float, sample.split())
    rgb = list(map(linear, [r, g, b]))
    for row, expected in zip(matrix, out[:3]):
        component = gamma(sum(a * x for a, x in zip(row, rgb)))
        errors.append(abs(min(1, max(0, component)) - expected))
print(f"{len(errors) // 3} samples, largest component error in double precision {max(errors):.3g}")
