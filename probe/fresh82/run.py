"""Compile synthetic icons once and keep every catalog that succeeds."""
import hashlib
import json
from pathlib import Path
import platform
import subprocess as sp
import sys

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parent))
from stages import compile_icon


def main():
    assert Path.cwd() == ROOT
    sp.run(['shasum', '-a', '256', '-c', 'inputs.sha256'], check=True, stdout=sp.DEVNULL)
    cases = [icon for group in ('control', 'fresh', 'clip') for icon in sorted(Path(group).glob('*.icon'))]
    assert len({c.stem for c in cases}) == len(cases) == 28
    for icon in cases:
        json.loads((icon / 'icon.json').read_text())
    if sys.argv[1:] == ['--check']:
        print('input check passed for', len(cases), 'synthetic cases')
        return
    assert platform.machine() == 'arm64' and platform.system() == 'Darwin'
    version = sp.check_output(['xcodebuild', '-version'], text=True)
    assert '27C47' in version, version
    system = sp.check_output(['sw_vers'], text=True)
    print(version, system, flush=True)
    meta = {'build': version, 'system': system, 'catalogs': {}}
    Path('out').mkdir()
    for icon in cases:
        car = Path('out', icon.stem, 'Assets.car')
        try:
            failed = compile_icon(icon)
        except Exception as error:
            failed = error
        if failed or not car.is_file():
            print('compile failed', icon.stem, failed, flush=True)
            continue
        data = car.read_bytes()
        if b'27.3 (27C47)' not in data:
            print('wrong compiler', icon.stem, flush=True)
            continue
        meta['catalogs'][icon.stem] = hashlib.sha256(data).hexdigest()
        Path('out/manifest.json').write_text(json.dumps(meta, indent=2))
    print('compiled', len(meta['catalogs']), 'of', len(cases), flush=True)
    if len(meta['catalogs']) != len(cases):
        raise SystemExit(1)


if __name__ == '__main__':
    main()
