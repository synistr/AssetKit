"""Dense test charts for compositing, opacity, SVG color and geometric coverage."""
import concurrent.futures
import random
import shutil
from pathlib import Path
import subprocess as sp
import sys
from observe_cases import MODES, layer, write, OFF, srgb, p3


def chart(seed, count=32):
    rng = random.Random(seed)
    side = 1024 // count
    out = []
    for i in range(count * count):
        rgb = '%06x' % rng.randrange(1 << 24)
        alpha = rng.randrange(1, 1000) / 1000 if i % 4 else rng.choice([.125, .25, .333, .5, .666, .75, .875, 1])
        out.append(f'<rect x="{i%count*side}" y="{i//count*side}" width="{side}" height="{side}" '
                   f'fill="#{rgb}" fill-opacity="{alpha}"/>')
    return ''.join(out), ''


def generate(src):
    bg = {'solid': srgb(.31, .534, .77)}
    images = {'front.svg': chart(799), 'base.svg': chart(661)}
    for k in ['front', 'base']:
        write(src, 'swatch-'+k, svgs={k+'.svg': images[k+'.svg']}, layers=[layer(k)], group=OFF, fill=bg)
    for m in MODES:
        layers = [layer('front', **{'blend-mode':m}),layer('base')]
        write(src,'blend-'+m, svgs=images, layers=layers, group=OFF, fill=bg)
        write(src,'canvas-'+m, svgs={'front.svg':images['front.svg']}, layers=[layer('front')],
              group=OFF | {'blend-mode':m}, fill=bg)
    for m in ['soft-light','multiply','overlay']:
        write(src,'wide-'+m,svgs={'front.svg':images['front.svg']},layers=[layer('front')],
              group=OFF | {'blend-mode':m},fill={'solid':p3(1,.038,.55)})
    for m in ['normal','screen','multiply']:
        layers=[layer('front', **{'blend-mode':m,'opacity':.52}), layer('base',opacity=.73)]
        write(src,'opacity-'+m,svgs=images,layers=layers,group=OFF|{'opacity':.625},fill=bg)
    rng = random.Random(217)
    for name in ['faces','volume','neutral']:
        defs = []
        out = []
        for i in range(512):
            if name=='faces':
                a,b = rng.randrange(256),rng.randrange(256)
                tri=[a,b,255 if i%2 else 0]
                rgb=tri[i%3:]+tri[:i%3]
            elif name=='volume':
                rgb=[rng.randrange(256) for _ in range(3)]
            else:
                rgb=[i%256]*3
            col='#'+bytes(rgb).hex()
            opa=.525 if name=='neutral' and i>=256 else 1
            defs.append(f'<linearGradient id="t{i}"><stop offset="0" stop-color="{col}" stop-opacity="{opa}"/>'
                        f'<stop offset="1" stop-color="{col}" stop-opacity="{opa}"/></linearGradient>')
            out.append(f'<rect y="{2*i}" width="1024" height="2" fill="url(#t{i})"/>')
        data='<defs>'+''.join(defs)+'</defs>'+''.join(out)
        write(src,'stops-'+name,svgs={'colors.svg':(data,'')},layers=[layer('colors')],group=OFF,fill=bg)
    return sorted(src.glob('*.icon'))


def run():
    src=Path('cases27')
    cases=generate(src)
    print(len(cases),'icons',flush=True)
    if '--generate' in sys.argv:return
    root=Path('out/probes').resolve()
    root.mkdir(parents=True)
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
            print(result.stderr[:350])
            return []
        shutil.copyfile(folder/'Assets.car',root/(n+'.car'))
        return [f'{n} {n} {i}' for i in [0,2]]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        manifest=sum(pool.map(single,cases),[])
    (root/'input.bin').write_text('\n'.join(manifest))
    print('captures',len(manifest),flush=True)
    assert len(manifest)==2*len(cases)


def compact():
    root=Path('out/probes')
    for p in root.glob('*.raw'):
        if '-image' not in p.name:continue
        image=p.read_bytes()
        stride=len(image)//(1024*1024)
        assert stride in [2,8]
        if p.name.startswith('stops-'):
            out=b''.join(image[i:i+stride*32] for i in ((y*1024)*stride for y in range(1024)))
            p.with_suffix('.stripe').write_bytes(out)
        elif '-image0.' in p.name:
            pixels=[image[i:i+stride] for i in ((y*1024+x)*stride for y in range(16,1024,32) for x in range(16,1024,32))]
            p.with_suffix('.grid').write_bytes(b''.join(pixels))
        else:
            samples=[image[i:i+8*stride] for i in (((Y+y)*1024+X)*stride for Y in range(12,1024,32)
                                                     for y in range(8) for X in range(12,1024,32))]
            p.with_suffix('.period').write_bytes(b''.join(samples))
    keep=False
    with open(root/'record.txt') as lines,open(root/'stops.txt','w') as result:
        for line in lines:
            if line.startswith('PREFIX '):keep=line.startswith('PREFIX stops-')
            if keep and ('axial-gradient=' in line or line.startswith(('PREFIX ','draw ','output '))):
                result.write(line)


if __name__=='__main__':
    if '--compact' in sys.argv:compact()
    else:run()
