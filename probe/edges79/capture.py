"""Measure only freshly compiled synthetic icons, also trying the shared-heap variant."""
import os
from pathlib import Path
import subprocess as sp
import sys
import tempfile

def capture(name, app, shared):
    src = Path('out', name, 'Assets.car')
    if not src.is_file():
        return
    tag = name + ('-shared' if shared else '-default')
    dest = Path('out', 'measurements', tag)
    dest.mkdir(parents=True)
    env = dict(os.environ, RB_XML_RECORDER='2')
    if shared:
        env['RB_USE_HEAPS'] = '0'
    with tempfile.TemporaryDirectory() as work:
        tmp = Path(work)
        (tmp / (name+'.car')).write_bytes(src.read_bytes())
        (tmp / 'input.bin').write_text(f'{name} {name} {app}\n')
        p = sp.run(['./distance', str(tmp), sys.argv[1]], env=env, stdout=sp.PIPE, stderr=sp.STDOUT, timeout=90)
        lines = [t.strip() for t in p.stdout.decode(errors='replace').splitlines() if
                 any(k in t for k in ('DEVICE ', 'SNAP ', 'VIEWPORT ', 'GEOMETRY ', '<transform ', 'font="',
                                      'placeholder(1,', '<display-list xmlns', 'DONE ', 'no stack '))]
        (dest / 'notes.txt').write_text('\n'.join(lines)+'\n')
        count = 0
        for f in sorted(tmp.glob('stage-*.raw')):
            stage = int(f.name.split('-')[1])
            if stage < 2 or (stage >= 17 and name in ('svg-text-black', 'letter-I-400-shadow')):
                (dest / f.name).write_bytes(f.read_bytes())
                count += 1
        print(tag, p.returncode, count, flush=True)

if __name__ == '__main__':
    for shared in (False, True):
        for name in ('svg-text-black', 'letter-A-200-visible', 'letter-I-400-shadow',
                     'edge-wedge', 'edge-joint', 'edge-tip', 'solo-a-0', 'mixed-a-2', 'solo-i-1', 'line-grid'):
            try:
                capture(name, int(name == 'letter-I-400-shadow'), shared)
            except sp.TimeoutExpired:
                print(name, 'measurement timeout', flush=True)
