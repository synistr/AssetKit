"""Compile the synthetic inputs and keep the outputs from each successful step."""
import hashlib
import json
from pathlib import Path
import platform
import subprocess as sp
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parent))
from stages import compile_icon
import make_probes10
import make_probes52


def originals(tmp):
    make_probes10.main(tmp / 'drawings')
    make_probes52.generate(tmp / 'components')
    return [tmp / 'drawings/svg-text-black.icon', tmp / 'components/letter-A-200-visible.icon',
            tmp / 'components/letter-I-400-shadow.icon']


def main():
    assert Path.cwd() == ROOT
    check = sys.argv[1:] == ['--check']
    with tempfile.TemporaryDirectory() as work:
        cases = sorted(Path('diagnostic').glob('*.icon')) + originals(Path(work))
        assert len({c.stem for c in cases}) == 11
        for icon in cases:
            json.loads((icon / 'icon.json').read_text())
            assert (icon / 'Assets/shape.svg').is_file(), icon
        if check:
            print('input check passed for', len(cases), 'synthetic cases')
            return
        assert platform.machine() == 'arm64' and platform.system() == 'Darwin'
        version = sp.check_output(['xcodebuild', '-version'], text=True)
        assert '27C47' in version, version
        meta = {'build': version, 'catalogs': {}}
        Path('out').mkdir(exist_ok=True)
        for icon in cases:
            car = Path('out', icon.stem, 'Assets.car')
            if compile_icon(icon) or not car.is_file():
                print('compile failed', icon.stem, flush=True)
                continue
            data = car.read_bytes()
            if b'27.3 (27C47)' not in data:
                print('wrong compiler', icon.stem, flush=True)
                continue
            meta['catalogs'][icon.stem] = hashlib.sha256(data).hexdigest()
            Path('out/manifest.json').write_text(json.dumps(meta, indent=2))
        if len(meta['catalogs']) != len(cases):
            raise SystemExit(1)


if __name__ == '__main__':
    main()
