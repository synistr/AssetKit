"""Measure geometry, fill, opacity, and backdrop passes separately."""
import make_probes35 as probe
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

probe.CASES = [
    (8, 'rim4', 'ring-white-4', 0),
    (8, 'rim40', 'ring-dadada-40', 0),
    (8, 'rim40d', 'ring-dadada-40', 1),
    (9, 'gradstroke', 'svg-stroke-gradient-white-c0', 0),
    (9, 'gradstroked', 'svg-stroke-gradient-white-c0', 1),
    (10, 'line0', 'svg-line-white-stroke', 0),
    (10, 'polyd', 'svg-polyline-white-stroke', 1),
    (12, 'diag0', 'svg-marker-black', 0),
    (14, 'mult', 'g-blend', 1),
    (9, 'rad', 'svg-radial-white-e0', 0),
    (9, 'radt', 'svg-radial-white-e0', 2),
    (9, 'mask0', 'svg-black-masked', 0),
    (10, 'pat0', 'svg-pattern-black', 0),
    (10, 'stops', 'svg-gradient-stop-default', 1),
    (10, 'line', 'svg-line-white-stroke', 1),
    (10, 'poly', 'svg-polyline-white-stroke', 0),
    (12, 'diag', 'svg-marker-black', 1),
    (12, 'op', 'le-opacity-default-dark', 0),
    (12, 'opd', 'le-opacity-default-dark', 1),
    (12, 'opt', 'le-opacity-default-dark', 2),
    (14, 'col', 'g-shadow-layer-color', 0),
    (14, 'cold', 'g-shadow-layer-color', 1),
    (14, 'blurt', 'g-blur-specs-default-dark', 2),
    (15, 'sat', 'px-shadow-layer-color-10', 0),
    (15, 'satd', 'px-shadow-layer-color-10', 1),
]
with TemporaryDirectory() as d:
    probe.generate(Path(d))
    if sys.argv[1] == '--check': sys.exit(0)
    status = probe.collect(Path(d),sys.argv[1])
    for p in Path("out/checks").glob("*/stage-*.raw"):
        i = int(p.name.split('-')[1])
        if i >= 9 and i <= 16 and p.name.endswith(('-65.raw','-115.raw')) and p.parent.name not in ('sat','satd','cjump'):
            p.unlink()
    sys.exit(status)
