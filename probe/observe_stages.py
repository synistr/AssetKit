"""Measure rendering and catalog conversion independently for a handful of generated icons."""
import hashlib
import os
from pathlib import Path
import subprocess as sp
import shutil
import sys
import time
from make_probes19 import main as colors
from make_probes12 import write
from make_probes16 import srgb, p3, OFF

ROOT = Path('out').resolve()
TMP = Path(sp.check_output(['getconf', 'DARWIN_USER_TEMP_DIR'], text=True).strip()).resolve()
PRIVATE = ROOT / 'tmp'
PRIVATE.mkdir(exist_ok=True)
MARK = 'AKProbe21'
def describe():
    path = Path(os.environ['DEVELOPER_DIR']) / 'Platforms/iPhoneOS.platform/System/AssetRuntime/System/Library/PrivateFrameworks'
    # Report whether the 27.2 texture and 27.3 texture match. No Apple resources are exported.
    rb = path/'RenderBox.framework/RenderBox'
    try:
        table = sp.check_output(['nm', '-arch', 'arm64', '-an', str(rb)], text=True)
        addr = int(next(row.split()[0] for row in table.splitlines() if row.endswith('10noise_dataE')),16)
        raw = rb.read_bytes()
        if raw[:4]==bytes.fromhex('cffaedfe'):
            print('32x32 digest',hashlib.sha256(raw[addr:addr+4096]).hexdigest(),flush=True)
    except Exception as e:
        print('No named dither symbol', type(e).__name__)
    coreui = path/'CoreUI.framework/CoreUI'
    try:
        result = sp.check_output(['otool','-arch','arm64','-tvV',str(coreui)],text=True)
        lines = result.splitlines()
        for i,s in enumerate(lines):
            if 'vImageConvert_' in s and 'dithered' in s:
                print(s.split('_vImageConvert_')[-1][:60], [t.split('#')[-1] for t in lines[i-6:i] if 'w2,' in t and '#' in t])
    except Exception as e:
        print('No conversion metadata',type(e).__name__)
def compile_icon(name, icon):
    target = ROOT / name
    target.mkdir()
    temp = PRIVATE/name
    temp.mkdir()
    final = temp/(MARK+'-'+name+'.icon')
    shutil.copytree(icon,final)
    args = ['xcrun','actool',str(final),'--compile',str(target),'--app-icon',final.stem,
            '--platform','iphoneos','--minimum-deployment-target','18.0','--target-device','iphone',
            '--target-device','ipad','--output-partial-info-plist',str(target/'partial.plist'),
            '--output-format','human-readable-text']
    env = dict(os.environ, TMPDIR=str(temp)+'/', RB_XML_RECORDER='2', RB_VERBOSE='1',
               RB_XML_RESOURCE_PATH=str(temp/'rb'))
    opened={}
    start=time.monotonic()
    with (temp/'compile.log').open('w') as log:
        proc=sp.Popen(args,env=env,stdout=log,stderr=sp.STDOUT)
        while proc.poll() is None:
            # Just the generated icon's own intermediate files. The asset runtime
            # process can use the Darwin user temp directory instead of TMPDIR.
            for folder in (TMP,temp):
                for f in folder.glob(final.stem+'*.png'):
                    if f in opened or f.is_symlink(): continue
                    try: opened[f]=f.open('rb')
                    except FileNotFoundError: pass
            time.sleep(.002)
    print(name,'status',proc.returncode,'seconds',round(time.monotonic()-start,1),len(opened),'intermediates',flush=True)
    for i,(f,h) in enumerate(opened.items()):
        with h:
            data=h.read()
            if data.startswith(b'\x89PNG'):
                print(' ',f.name[:75],len(data),data[24:26].hex(),flush=True)
                (target/f'stage{i}.png').write_bytes(data)
    keep=[]
    for line in (temp/'compile.log').read_text(errors='replace').splitlines():
        if line.startswith('<') and 'data=' not in line and len(line)<1600 or 'RBXML' in line or 'RBDevice' in line or 'error:' in line:
            keep.append(line[:1600])
    (target/'operations.txt').write_text('\n'.join(keep[:800]))
    if name in ('gray-1','p3-ocean','ramp-srgb-color','glass','gray-127_5'):
        path = target/'export.png'
        tool=['xcrun','ictool',str(final),'--export-image','--output-file',str(path),
              '--platform','iOS','--rendition','Default','--width','1024','--height','1024','--scale','1','--design-generation','27']
        res=sp.run(tool,capture_output=True,env=env,timeout=60)
        print('ictool',name,res.returncode,path.stat().st_size if path.is_file() else 'no export',flush=True)
        if res.returncode:
            print(res.stderr[:400],flush=True)
    return proc.returncode
if __name__=='__main__':
    describe()
    folder=Path('probes21')
    colors(folder)
    write(folder,'glass',fill={'solid':p3(.9,.1,.1,.5)})
    names=['gray-1','gray-2','gray-0','gray-127_5','gray-254','p3-ocean','srgb-ocean','ramp-srgb-color','tint-30','glass']
    sys.exit(max(compile_icon(n,folder/(n+'.icon')) for n in names))
