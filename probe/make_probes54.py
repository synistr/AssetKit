"""Measure geometry and intermediate surfaces when shared textures are used."""
from pathlib import Path
import tempfile
import os
import subprocess as sp
import importlib
import sys
import shutil
import concurrent.futures
import make_probes52 as components

cases = [
    (15,'cjump','px-glass-gray-on-black',0),
    (10,'text','svg-text-white',1),
    (12,'ts','svg-text-black-tspan-white',1),
    (10,'text2','svg-text-black',0),
    (10,'poly','svg-polyline-white-stroke',0),
    (12,'diag','svg-marker-black',1),
    (52,'glyphA','letter-A-200-all',0),
    (52,'glyphI','letter-I-400-all',0),
    (52,'smallI','letter-I-200-visible',0),
    (52,'glow','adjacent-50',0),
    (52,'r304','radius-304',0),
    (52,'r150','radius-150',0),
    (52,'r302','radius-302',0),
    (52,'r255','radius-255',0),
]


def capture(item,root,lib):
    n,label,name,app=item
    icon=root/str(n)/(name+'.icon')
    dest=Path('out/heaps',label).resolve()
    dest.mkdir(exist_ok=True,parents=True)
    obj=root/label
    obj.mkdir()
    args=['xcrun','actool',str(icon),'--compile',str(obj),'--app-icon',name,'--platform','iphoneos',
          '--minimum-deployment-target','18.0','--target-device','iphone','--target-device','ipad',
          '--output-partial-info-plist',str(obj/'partial.plist'),'--output-format','human-readable-text']
    sp.run(args,stdout=sp.DEVNULL,check=True)
    shutil.copyfile(obj/'Assets.car',dest/(name+'.car'))
    (dest/'input.bin').write_text(f'{name} {name} {app}\n')
    p=sp.run(['./distance',str(dest),lib],env={**os.environ,'RB_XML_RECORDER':'2','RB_USE_HEAPS':'0'},
             stdout=sp.PIPE,stderr=sp.STDOUT)
    meta=[l.strip() for l in p.stdout.decode('utf8','replace').splitlines() if
          any(k in l for k in ('font="','gradient-mask','simplifiedShapeAwareGradientMask','<transform ','placeholder(1,',
                                '<display-list xmlns','SNAP ','FILTER ','IMAGE_PARAMS ','VIEWPORT ','GEOMETRY ','DEVICE ',
                                '<image ','<rect ','<linear-gradient ','<path ','opacity=','<draw ','<group '))]
    (dest/'notes.txt').write_text('\n'.join(meta)+'\n')
    raw=sorted(dest.glob('stage-*.raw'))
    print(label,len(raw),p.returncode,flush=True)
    for f in raw:
        k=int(f.name.split('-')[1])
        keep=(k<=2 or label=='diag' and k==3 or
              (label in ('cjump','text','ts','text2','poly','diag','glyphA','glyphI','glow') and
              (k>=17 or k==16 and label=='cjump')))
        if not keep:f.unlink()
    return int(p.returncode!=0 or not raw)


if __name__=='__main__':
    with tempfile.TemporaryDirectory() as d:
        path=Path(d)
        for n in {q[0]for q in cases}:
            if n==52:components.generate(path/str(n))
            else:importlib.import_module('make_probes'+str(n)).main(path/str(n))
        for n,lab,name,app in cases:
            assert (path/str(n)/(name+'.icon')/'icon.json').exists(),name
        if sys.argv[1]!='--check':
            with concurrent.futures.ThreadPoolExecutor(2) as pool:
                if any(pool.map(lambda p:capture(p,path,sys.argv[1]),cases)):raise SystemExit(1)
