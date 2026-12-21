"""Generate reproducible swatches and fresh test icons. Save only our own rendering results."""
import concurrent.futures
import json
from pathlib import Path
import random
import shutil
import subprocess as sp
import sys
from make_probes12 import write, p3
from make_probes16 import OFF,srgb
from make_probes15 import main as materials
from make_probes20 import main as blends
MODES = 'normal darken lighten hard-light overlay soft-light screen multiply plus-lighter plus-darker'.split()
def layer(name,**kw):
    return {'name':name,'image-name':name+'.svg','glass':False,**kw}
def chart(seed, count=16):
    rng = random.Random(seed)
    side=1024//count
    out=[]
    for i in range(count**2):
        rgb='%06x'%rng.randrange(16777216)
        opacity=[1,.75,.5,.25,.125,.875,rng.randrange(1,1000)/1000,rng.randrange(1,1000)/1000][(i//(count//2)+seed)%8]
        out.append(f'<rect x="{i%count*side}" y="{i//count*side}" width="{side}" height="{side}" fill="#{rgb}" fill-opacity="{opacity}"/>')
    return ''.join(out),''
def build(src):
    cases=src/'charts'
    bg={'solid':srgb(.254,.761,.438)}
    swatches={'base.svg':chart(81),'front.svg':chart(37)}
    for mode in MODES:
        layers=[layer('front',**{'blend-mode':mode}),layer('base')]
        write(cases,'blend-'+mode,svgs=swatches,layers=layers,group=OFF,fill=bg)
    for k in ['front','base']:
        write(cases,'swatch-'+k,svgs={k+'.svg':swatches[k+'.svg']},layers=[layer(k)],group=OFF,fill=bg)
    layers=[layer('front')]
    for mode in MODES:
        write(cases,'canvas-'+mode,svgs={'front.svg':swatches['front.svg']},layers=layers,group=OFF|{'blend-mode':mode},fill=bg)
    blends(src/'known')
    materials(src/'materials')
    cases=src/'holdout'
    for k,fill in [('blue',{'solid':srgb(.07,.249,.727)}),('dim',{'solid':p3(.02,.07,.17)}),
                   ('ice',{'solid':p3(.998,1,.985)}),('frost',{'linear-gradient':[srgb(.63,.09,.21),srgb(.59,.82,.127)]})]:
        write(cases,'new-'+k,svgs={'blank.svg':('','')},layers=[layer('blank')],group=OFF,fill=fill)
    for r in [111,243,373]:
        doc=f'<circle cx="512" cy="512" r="{r}" fill="#7465a8"/>'
        write(cases,'new-disc-'+str(r),svgs={'disc.svg':(doc,'')},layers=[layer('disc')],group=OFF,fill=bg)
    for mode in ['darken','overlay','normal','soft-light']:
        images={'base.svg':chart(207,8),'front.svg':chart(169,8)}
        layers=[layer('front',**{'blend-mode':mode}),layer('base')]
        write(cases,'new-mix-'+mode,svgs=images,layers=layers,group=OFF,fill={'solid':p3(.7,.19,.53)})
    write(cases,'new-leaf',svgs={'icon.svg':('<path d="M512 112 C760 320 868 590 518 850 C186 620 228 310 512 112 Z" fill="#489268"/>','')},layers=[layer('icon')],group=OFF,fill=bg)
    write(cases,'new-glass',svgs={'shape.svg':('<rect x="260" y="185" width="520" height="624" fill="#764E12"/>','')},fill=bg)
    return list((src/'charts').glob('*.icon'))+list(cases.glob('*.icon'))+[
        src/'known'/('layer-'+m+'.icon') for m in ['soft-light','normal','darken','multiply','overlay']]+[
        src/'materials'/(n+'.icon') for n in ['px-glass-square-gray-on-black','px-glass-gray-on-black','px-shadow-neutral-5','px-shadow-layer-color-5']]
def main():
    src=Path('cases26')
    cases=sorted(build(src))
    print(len(cases),'icons',flush=True)
    if '--generate' in sys.argv:return
    root=Path('out/probes').resolve()
    root.mkdir(parents=True)
    target=Path('out/holdout').resolve()
    target.mkdir(parents=True)
    def single(icon):
        n=icon.stem
        folder=src/'results'/n
        folder.mkdir(parents=True)
        args=['xcrun','actool',str(icon),'--compile',str(folder),'--app-icon',n,
              '--platform','iphoneos','--minimum-deployment-target','18.0','--target-device','iphone',
              '--target-device','ipad','--output-partial-info-plist',str(folder/'partial.plist'),
              '--output-format','human-readable-text']
        result=sp.run(args,capture_output=True)
        print(n,result.returncode,flush=True)
        if result.returncode:
            print(result.stderr[:240])
            return []
        if n.startswith('new-'):
            out=target/n
            out.mkdir()
            shutil.copyfile(folder/'Assets.car',out/'Assets.car')
            return []
        shutil.copyfile(folder/'Assets.car',root/(n+'.car'))
        return [f'{n} {n} {i}' for i in [0,2]]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        manifest=sum(pool.map(single,cases),[])
    (root/'input.bin').write_text('\n'.join(manifest))
    print('captures',len(manifest),flush=True)
    assert len(manifest)==2*sum(not q.stem.startswith('new-') for q in cases)
    assert len(list(target.glob('*/Assets.car')))==sum(q.stem.startswith('new-') for q in cases)
def compact():
    root=Path('out/probes')
    for p in root.glob('*.raw'):
        if 'texture' in p.name:continue
        if '-image' not in p.name:
            p.unlink()
            continue
        if p.name.startswith('px-'):continue
        image=p.read_bytes()
        stride=len(image)//(1024*1024)
        assert stride in [2,8]
        # Center and a dither period of each tile. Full flat outputs stay untouched in the validation set.
        if '-image0.' in p.name:
            pixels=[image[i:i+stride] for i in ((y*1024+x)*stride for y in range(32,1024,64) for x in range(32,1024,64))]
            p.with_suffix('.grid').write_bytes(b''.join(pixels))
        else:
            samples=[image[i:i+32*stride] for i in (((Y+y)*1024+X)*stride for Y in range(16,1024,64) for y in range(32) for X in range(16,1024,64))]
            p.with_suffix('.period').write_bytes(b''.join(samples))
        p.unlink()
if __name__=='__main__':
    if '--compact' in sys.argv:compact()
    else:main()
