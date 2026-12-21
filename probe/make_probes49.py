"""Repeat the same synthetic actool inputs with independent output directories."""
import concurrent.futures
import shutil
import importlib
from pathlib import Path
from stages import compile_icon
from tempfile import TemporaryDirectory

samples = {
    8: ['ring-white-4'],
    10: ['svg-text-white', 'svg-polyline-white-stroke'],
    12: ['svg-text-black-tspan-white'],
    14: ['g-blur-specs-default-dark'],
    15: ['px-glass-gray-on-black', 'px-tr-gray-5', 'px-glass-square-gray-on-black'],
}
with TemporaryDirectory() as work:
    src=Path(work)
    inputs=[]
    for group,names in samples.items():
        folder=src/str(group)
        importlib.import_module('make_probes'+str(group)).main(folder)
        for name in names:
            icon=folder/(name+'.icon')
            assert icon.is_dir(), name
            inputs.append(icon)
    for k in range(2):
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            codes=list(pool.map(compile_icon,inputs))
        if any(codes):
            raise SystemExit(1)
        dst=Path("out")/("repeat"+str(k))
        dst.mkdir()
        for icon in inputs:
            shutil.move(str(Path("out")/icon.stem),str(dst/icon.stem))
