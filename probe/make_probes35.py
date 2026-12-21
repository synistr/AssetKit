"""Measure the filters on generated icons and compare the edge, blur and gradient stages."""
import importlib, os, shutil, subprocess as sp, sys
from pathlib import Path
from tempfile import TemporaryDirectory

CASES = [
    (15,'cjump','px-glass-gray-on-black',0),
    (15,'sw','px-shadow-neutral-5',0),
    (15,'sc','px-shadow-layer-color-5',0),
    (8,'png','png-gray-d8-unfilled',0),
    (8,'pngt','ls-png-white',2),
    (8,'alpha','alpha-d9-0500',0),
    (8,'grad','grad-e0-f0',0),
    (8,'ring','ring-dadada-4',1),
    (8,'tiny','small-d9d9d9',0),
    (9,'mask','svg-black-masked',1),
    (10,'pat','svg-pattern-black',1),
    (10,'sym','svg-symbol-black-unused',0),
    (10,'text','svg-text-white',1),
    (12,'nest','svg-nested-svg-black',1),
    (12,'ts','svg-text-black-tspan-white',1),
    (14,'blur','g-blur-specs-default-dark',1),
    (14,'blur5','g-blur-specs-default-dark',0),
]

def generate(tmp):
    for n in sorted(set(c[0] for c in CASES)):
        importlib.import_module('make_probes'+str(n)).main(tmp/str(n))
    for n,short,name,appearance in CASES:
        assert (tmp/str(n)/(name+'.icon')/'icon.json').exists(),name

def collect(tmp,lib):
    errors=0
    for n,short,name,app in CASES:
        root=tmp/str(n)
        dest=Path('out/checks',short).resolve()
        dest.mkdir(parents=True)
        obj=root/short
        obj.mkdir()
        result=sp.run(['xcrun','actool',str(root/(name+'.icon')),'--compile',str(obj),'--app-icon',name,
                       '--platform','iphoneos','--minimum-deployment-target','18.0','--target-device','iphone',
                       '--target-device','ipad','--output-partial-info-plist',str(obj/'partial.plist'),
                       '--output-format','human-readable-text'],stdout=sp.DEVNULL)
        if result.returncode:
            print(short,'compile failed',flush=True)
            errors+=1
            continue
        shutil.copyfile(obj/'Assets.car',dest/(name+'.car'))
        (dest/'input.bin').write_text(f'{name} {name} {app}\n')
        p=sp.run(['./distance',str(dest),lib],env={**os.environ,'RB_XML_RECORDER':'2'},stdout=sp.PIPE,stderr=sp.STDOUT)
        meta=[l.strip() for l in p.stdout.decode('utf8','replace').splitlines() if
              any(k in l for k in ('font="','gradient-mask','simplifiedShapeAwareGradientMask','<transform ','placeholder(1,',
                                    '<display-list xmlns','SNAP ','FILTER ','IMAGE_PARAMS ','VIEWPORT ','GEOMETRY ','DEVICE ','<image ','<rect ','<linear-gradient ','<path '))]
        (dest/'notes.txt').write_text('\n'.join(meta)+'\n')
        raw=sorted(dest.glob('stage-*.raw'))
        if short=='cjump':
            for l in meta:
                if l.startswith('FILTER '):print(l)
        print(short,len(raw),p.returncode,flush=True)
        if p.returncode or not raw:errors+=1
        for file in raw:
            step=int(file.name.split('-')[1])
            if short=='cjump':
                retain=step in (0,1,11,12,13,16,18)
            elif short in ('sw','sc'):
                retain=step in (1,2,3,4,5)
            else:
                retain=('-65.raw' not in file.name or step==3 or short in ('png','alpha') and step in (11,12,15)) and step!=16
            if not retain:file.unlink()
    return errors

if __name__=='__main__':
    with TemporaryDirectory() as d:
        generate(Path(d))
        if sys.argv[1]!='--check':sys.exit(collect(Path(d),sys.argv[1]))
