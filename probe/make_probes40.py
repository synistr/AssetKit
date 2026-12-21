"""Compare synthetic geometry, glyph sizing and fractional position at both render scales."""
from pathlib import Path
import os, shutil, subprocess as sp, sys
from make_probes12 import write

source=Path("cases40")
root=Path("out/shapes").resolve()
def lettering(size, x=212, y=600, glyph='A', family='serif'):
    return f'<text x="{x}" y="{y}" font-family="{family}" font-size="{size}" fill="white">{glyph}</text>'

cases={
    "default-text": lettering(400),
    "explicit-text": lettering(400,family='Times New Roman'),
    "short-text": lettering(200,312),
    "high-text": lettering(600,180,780),
    "descender": lettering(300,glyph="Q"),
    "short-height": lettering(220,glyph="F"),
    "stem": lettering(380,glyph="I"),
    "open": lettering(320,glyph="C"),
    "block": '<rect x="200" y="200" width="560" height="560" fill="none"/>'+lettering(400),
    "padded": '<rect x="120" y="200" width="50" height="24" fill="white"/>'+lettering(400),
    "faint": '<circle cx="460" cy="480" r="205.5" fill="#cabeee" fill-opacity="0.5"/>',
    "frame": '<rect x="64" y="124" width="712" height="644" fill="#d2a838"/>',
    "group": '<g opacity="0.5"><rect x="212" y="212" width="600" height="600" fill="white"/></g>',
    "diagonal": '<path d="M212 212L812 812" stroke="white" stroke-width="40" fill="none"/>',
    "stroked": '<circle cx="512" cy="512" r="300" fill="none" stroke="white" stroke-width="4"/>',
}
for j in range(10):
    cases['offset-%d'%j]=lettering(400,210+j,598+j)
ok=0
for short,shape in cases.items():
    out=root/short
    out.mkdir(parents=True)
    obj=source/short
    obj.mkdir(parents=True)
    name='probe-'+short
    write(source,name,{"shape.svg":(shape,"")})
    sp.run(['xcrun','actool',str(source/(name+'.icon')),'--compile',str(obj),'--app-icon',name,
            '--platform','iphoneos','--minimum-deployment-target','18.0','--target-device','iphone',
            '--target-device','ipad','--output-partial-info-plist',str(obj/'partial.plist'),
            '--output-format','human-readable-text'], check=True, stdout=sp.DEVNULL)
    shutil.copyfile(obj/'Assets.car',out/(name+'.car'))
    (out/'input.bin').write_text(f'{name} {name} 0\n')
    print(short,flush=True)
    run=sp.run(['./distance',str(out),sys.argv[1]],env={**os.environ,'RB_XML_RECORDER':'2'},stdout=sp.PIPE,stderr=sp.STDOUT)
    meta=[line.strip() for line in run.stdout.decode('utf8','replace').splitlines() if any(x in line for x in ('font="','gradient-mask','simplifiedShapeAwareGradientMask','<transform ','placeholder(1,','<display-list xmlns','SNAP '))]
    (out/'measurements.txt').write_text('\n'.join(meta)+'\n')
    for line in meta:
        if 'font="' in line or 'GradientMask(' in line:print(line[:175])
    raw=sorted(out.glob('stage-*.raw'))
    if run.returncode==0 and raw:ok+=1
    else:print(run.returncode,run.stdout[-180:])
    for p in raw:
        step=int(p.name.split('-')[1])
        if not (p.name.endswith('-80.raw') or (step<2 and not short.startswith('offset')) or (p.name.endswith('-10.raw') and short in ('default-text','padded','faint','frame','group'))):p.unlink()
    print(short,'captures',len(raw),flush=True)
if ok!=len(cases):sys.exit(1)
