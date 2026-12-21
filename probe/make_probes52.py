"""Isolate vector coverage, lighting, and the shadow from the same source."""
import concurrent.futures
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile
from make_probes12 import write, p3, WHITE, GROUP
from make_probes15 import OFF
from stages import compile_icon

BLACK = {"solid": p3(0,0,0)}
ALONE = [{"image-name":"shape.svg","name":"shape","glass":False}]
SHADOW = {**OFF,"shadow":{"kind":"neutral","opacity":0.5}}


def generate(root):
    root.mkdir(exist_ok=True,parents=True)
    for size in (200,400):
        for letter in ("A","I"):
            text=f'<text x="{212 if size==400 else 312}" y="600" font-size="{size}" fill="#808080">{letter}</text>'
            for tag,group,layers,fill in (("visible",OFF,ALONE,BLACK),("glass",OFF,None,BLACK),
                                          ("shadow",SHADOW,ALONE,WHITE),("all",GROUP,None,WHITE)):
                write(root,f"letter-{letter}-{size}-{tag}",{"shape.svg":(text,"")},layers,group,fill)
    for radius in (150,224,255,296,297,298,299,300,301,302,303,304,305,307,312,380):
        body=f'<circle cx="512" cy="512" r="{radius}" fill="#808080"/>'
        write(root,f"radius-{radius}",{"shape.svg":(body,"")},None,OFF,BLACK)
    for pct in (90,50,73):
        w=6*pct
        body=(f'<rect x="212" y="212" width="{w}" height="600" fill="white"/>'
              f'<rect x="{212+w}" y="212" width="{600-w}" height="600" fill="black"/>')
        write(root,f"adjacent-{pct}",{"shape.svg":(body,"")},None,GROUP,WHITE)


def capture(icon, lib):
    status=compile_icon(icon)
    if status:
        return status
    name=icon.stem
    dest=Path("out/components",name).resolve()
    dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.move(str(Path("out")/name),str(dest))
    if name.startswith(('radius-','adjacent-')) or name.endswith(('-all','-visible')):
        os.link(dest/'Assets.car',dest/(name+'.car'))
        (dest/'input.bin').write_text(f'{name} {name} 0\n')
        p=sp.run(['./distance',str(dest),lib],env={**os.environ,'RB_XML_RECORDER':'2'},stdout=sp.PIPE,stderr=sp.STDOUT)
        ops=[l for l in p.stdout.decode(errors='replace').splitlines() if
             any(k in l for k in ('DEVICE ','SNAP ','IMAGE_PARAMS ','VIEWPORT ','GEOMETRY ','<transform ','font="','gradient-mask','simplifiedShapeAwareGradientMask','placeholder(1,','<display-list xmlns'))]
        (dest/'notes.txt').write_text('\n'.join(ops)+'\n')
        for f in dest.glob('stage-*.raw'):
            if int(f.name.split('-')[1])>1 and not (name.startswith('adjacent-') and f.name.endswith('-80.raw')):
                f.unlink()
        if p.returncode:
            print('render failed',name,p.returncode,flush=True)
    return 0


if __name__=="__main__":
    with tempfile.TemporaryDirectory() as folder:
        root=Path(folder)
        generate(root)
        icons=sorted(root.glob('*.icon'))
        if len(sys.argv)>1:
            with concurrent.futures.ThreadPoolExecutor(2) as pool:
                codes=list(pool.map(lambda p:capture(p,sys.argv[1]),icons))
            if any(codes):
                raise SystemExit(1)
        else:
            print("Generated",len(icons))
