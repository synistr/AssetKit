"""Identify the selected typeface and compare the two shape passes at small or fractional bounds."""
from pathlib import Path
import os, shutil, subprocess as sp, sys
from make_probes12 import write

source=Path("cases34")
root=Path("out/shapes").resolve()
cases={
    "default-text": '<text x="212" y="600" font-size="400" fill="white">A</text>',
    "explicit-text": '<text font-family="Times New Roman" x="212" y="600" font-size="400" fill="white">A</text>',
    "times-text": '<text font-family="Times" x="212" y="600" font-size="400" fill="white">A</text>',
    "thin-outline": '<g stroke="#000000"><rect x="212" y="212" width="600" height="600" fill="#ffffff"/></g>',
    "bold-outline": '<rect x="212" y="212" width="600" height="600" fill="white" stroke="black" stroke-width="4"/>',
    "oblique": '<path d="M212 212L812 812" stroke="white" stroke-width="40" fill="none"/>',
    "oblique-join": '<polyline points="212,212 812,512 212,812" stroke="#ffffff" stroke-width="40"/>',
    "ring": '<circle cx="512" cy="512" r="300" fill="none" stroke="#ffffff" stroke-width="4"/>',
    "transparent": '<rect x="212" y="212" width="600" height="600" fill="transparent"/>',
    "nil-paint": '<rect x="212" y="212" width="600" height="600" fill="none"/>',
    "gradient": '<defs><radialGradient id="r"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#e0e0e0"/></radialGradient></defs><rect x="212" y="212" width="600" height="600" fill="url(#r)"/>',
}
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
        if int(p.name.split('-')[1])>7 or '-65.raw' in p.name:p.unlink()
    print(short,'captures',len(raw),flush=True)
if ok!=len(cases):sys.exit(1)
