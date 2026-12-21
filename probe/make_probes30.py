"""Use one catalog per observation, so each pass comes from a fresh render."""
from pathlib import Path
import subprocess as sp
import shutil
import sys
from make_probes15 import main as materials
from make_probes12 import write, GROUP

cases = [
    ('sjump', 'px-glass-square-gray-on-black', 0),
    ('cjump', 'px-glass-gray-on-black', 0),
    ('ttint', 'px-glass-gray-on-black', 2),
    ('djump', 'px-glass-black-on-blue', 1),
    ('tr', 'px-tr-gray-5', 0),
    ('sw', 'px-shadow-neutral-5', 0),
    ('sc', 'px-shadow-layer-color-5', 0),
    ('swr', 'shadow-rectangle', 0),
    ('blur', 'blur-circle', 1),
    ('blur5', 'blur-circle', 0),
    ('gt', 'gradient-panel', 1),
    ('gt0', 'gradient-panel', 0),
]
source = Path('cases30')
root = Path('out/distance').resolve()
materials(source)
write(source,"shadow-rectangle",{"shape.svg":('<rect x="212" y="212" width="600" height="600" fill="#ff8000"/>',"")},
      layers=[{"name":"shape","image-name":"shape.svg","glass":False}],
      group={"translucency":{"enabled":False,"value":0}})
write(source,"blur-circle",group=GROUP|{"blur-material-specializations":[{"value":0.5},{"appearance":"dark","value":0.8}]})
ramp=('<defs><linearGradient id="g" x1="212" y1="0" x2="812" y2="0" gradientUnits="userSpaceOnUse">'
      '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#000000"/></linearGradient></defs>'
      '<rect x="212" y="212" width="600" height="600" fill="url(#g)"/>')
write(source,"gradient-panel",{"shape.svg":(ramp,"")})
errs = 0
for short, name, appearance in cases:
    out=root/short
    out.mkdir(parents=True)
    obj=source/short
    obj.mkdir()
    sp.run(['xcrun','actool',str(source/(name+'.icon')),'--compile',str(obj),'--app-icon',name,
            '--platform','iphoneos','--minimum-deployment-target','18.0','--target-device','iphone',
            '--target-device','ipad','--output-partial-info-plist',str(obj/'partial.plist'),
            '--output-format','human-readable-text'], check=True, stdout=sp.DEVNULL)
    shutil.copyfile(obj/'Assets.car',out/(name+'.car'))
    (out/'input.bin').write_text(f'{name} {name} {appearance}\n')
    print(short,name,appearance,flush=True)
    status=sp.run(['./distance',str(out),sys.argv[1]])
    raw=sorted(out.glob('stage-*.raw'))
    if short not in ('sjump','cjump'):
        for p in raw:
            if '-65.raw' in p.name and 3<=int(p.name.split('-')[1])<=16 and short in ('ttint','djump','tr','blur','blur5','gt','gt0'):
                p.unlink()
            if short in ('sw','sc','swr') and int(p.name.split('-')[1])>5 and p.name.endswith('-115.raw'):
                p.unlink()
    if status.returncode or len(raw)<2:errs+=1
    print(short,'status',status.returncode,'captures',len(raw),flush=True)
sys.exit(errs)
