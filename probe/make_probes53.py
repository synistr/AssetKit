"""Discriminate lighting rules and validate on previously unmeasured shapes."""
import concurrent.futures
import itertools
import os
from pathlib import Path
import tempfile
import sys
from make_probes12 import write, p3, WHITE, GROUP
from make_probes15 import OFF
from stages import compile_icon


def level(x):
    return p3(x,x,x)


def lighting():
    # Select colors whose predictions split candidate rules. Record the
    # boundary on either side of the stored three-decimal precision.
    candidates = [(a/1000.,b/1000.) for a,b in itertools.product((0,199,200,500,700,799,800,849,850,900,925,950,960,975,979,980,989,990,991,999,1000),repeat=2)]
    rules = [(fn,t,cmp) for fn in (min,max,lambda x,y:(x+y)/2,lambda x,y:x,lambda x,y:y)
             for t in (.2,.5,.75,.8,.85,.9,.925,.95,.975,.98,.99,.999,1.) for cmp in (float.__ge__,float.__gt__)]
    predictions = [[cmp(fn(a,b),t) for fn,t,cmp in rules] for a,b in candidates]
    signatures = [0]*len(rules)
    for _ in range(12):
        def gain(k):
            bins = {}
            for sig,side in zip(signatures,predictions[k]):
                bins.setdefault(sig,[0,0])[side]+=1
            return sum(a*b for a,b in bins.values())
        k=max(range(len(candidates)),key=gain)
        if not gain(k): break
        a,b=candidates[k]
        yield f'choose-{round(1000*a)}-{round(1000*b)}',{'linear-gradient':[level(a),level(b)]}
        signatures=[2*x+flag for x,flag in zip(signatures,predictions[k])]
    for v in (0,0.2,0.50,0.8,0.85,0.9,0.925,0.95,0.98,0.989,0.98949,0.98951,0.99,0.991,0.999,1):
        yield f'flat-{round(v*100000)}',{'solid':level(v)}
    for a,b in ((1,0),(0,1),(1,.925),(.989,.989),(.99,.1),(.98,1),(.975,1),(.989,1)):
        yield f'two-{round(1000*a)}-{round(1000*b)}',{'linear-gradient':[level(a),level(b)]}
    for v in (.7,.9,.95,.98,.99,1):
        yield f'auto-{round(1000*v)}',{'automatic-gradient':level(v)}
    for r,g,b in [(1,.98,1),(.98,1,1),(1,1,.97),(1,1,.98),(.979,1,.98),(.2,1,1)]:
        yield f'rgb-{round(1000*r)}-{round(1000*g)}-{round(1000*b)}',{'solid':p3(r,g,b)}
    yield 'missing',None
    yield 'preset','automatic'


def generate(root):
    root.mkdir(exist_ok=True,parents=True)
    for name,bg in lighting():
        body='<rect x="212" y="212" width="600" height="600" fill="black"/>'
        write(root,'test-'+name,{'shape.svg':(body,'')},None,OFF,bg)
    for r in (93,132,180,254,283,311,318,320,333,350,409):
        body=f'<circle cx="512" cy="512" r="{r}" fill="#808080"/>'
        write(root,f'verify-r-{r}',{'shape.svg':(body,'')},None,OFF,{'solid':level(0)})
    for n,(x,y,w,h,fill) in enumerate(((133,204,322,277,.99),(203,150,595,312,.988),(164,91,666,453,1))):
        body=f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="#202020"/>'
        write(root,f'verify-rect-{n}',{'shape.svg':(body,'')},None,GROUP,{'solid':level(fill)})
    for n,(letter,sz,x,y,v) in enumerate((('A',300,292,614,.99),('I',246,359,529,.95),('F',356,201,584,1))):
        body=f'<text x="{x}" y="{y}" font-size="{sz}" fill="#808080">{letter}</text>'
        write(root,f'verify-text-{n}',{'shape.svg':(body,'')},None,GROUP,{'solid':level(v)})


def compile_one(p):
    status=compile_icon(p)
    root=Path('out')/p.stem
    captured=[]
    for line in (root/'actool.log').read_text(errors='replace').splitlines():
        if any(tag in line for tag in ('<display-list ','<draw ','<transform ','<group ','<rect ','<image ','<opacity ','<shape ')):
            captured.append(line)
    (root/'operations.txt').write_text('\n'.join(captured))
    if status:print(p.stem,(root/'actool.log').read_text(errors='replace')[-600:])
    return status


if __name__=='__main__':
    os.environ['RB_XML_RECORDER']='2'
    with tempfile.TemporaryDirectory() as d:
        root=Path(d)
        generate(root)
        icons=sorted(root.glob('*.icon'))
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            codes=list(pool.map(compile_one,icons))
        if any(codes):raise SystemExit(1)
