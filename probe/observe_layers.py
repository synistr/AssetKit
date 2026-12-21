"""Generate and capture our own icons and their intermediate shape rasters."""
from pathlib import Path
import shutil
import subprocess as sp
from make_probes20 import main as blends
from make_probes19 import main as colors
from make_probes12 import write, p3
from make_probes16 import OFF
root=Path('out/staged').resolve()
root.mkdir(parents=True)
probes=Path('probes24')
colors(probes/'flat')
blends(probes/'colors')
write(probes/'flat','glass',fill={'solid':p3(.9,.1,.1,.5)})
for radius in [210,150]:
    write(probes/'flat','circle'+str(radius),svgs={'shape.svg':(f'<circle cx="512" cy="512" r="{radius}" fill="#666666"/>','')},
          layers=[{'image-name':'shape.svg','name':'shape','glass':False}],group=OFF,fill={'solid':p3(0,0,0)})
manifest=[]
for n in ['tint-30','tint-20','tint-80','circle150','circle210','glass','group-multiply','colors','stops','alpha','neutrals','multi','gamma','layer-screen']:
    icon=next(probes.glob('*/'+n+'.icon'))
    folder=probes/('result-'+n)
    folder.mkdir()
    args=['xcrun','actool',str(icon),'--compile',str(folder),'--app-icon',n,
          '--platform','iphoneos','--minimum-deployment-target','18.0','--target-device','iphone',
          '--target-device','ipad','--output-partial-info-plist',str(folder/'partial.plist'),
          '--output-format','human-readable-text']
    result=sp.run(args,capture_output=True)
    print(n,result.returncode,flush=True)
    if result.returncode:
        print(result.stderr[:240])
        continue
    shutil.copyfile(folder/'Assets.car',root/(n+'.car'))
    for i in [0,2]:
        manifest.append(f'{n} {n} {i}')
(root/'input.bin').write_text('\n'.join(manifest))
