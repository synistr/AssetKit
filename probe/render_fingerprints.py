"""Compare the implementation of a rendering stage across toolchain builds.

The report contains sizes and digests only. Keep the executable, shader
programs and all supporting resources on their original host.
"""
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import sys


def fingerprint(data):
    return hashlib.sha256(data).hexdigest()


def arm64(data):
    magic, count = struct.unpack_from(">II", data)
    if magic not in (0xcafebabe, 0xcafebabf):
        return data
    fmt = ">IIQQII" if magic == 0xcafebabf else ">IIIII"
    for j in range(count):
        cpu, sub, off, size = struct.unpack_from(fmt, data, 8 + j*struct.calcsize(fmt))[:4]
        if cpu == 0x0100000c:
            return data[off:off+size]
    raise ValueError("no arm64 slice")


def binary(path):
    data = arm64(path.read_bytes())
    magic, cpu, _, _, count = struct.unpack_from("<5I", data)
    if (magic, cpu) != (0xfeedfacf, 0x0100000c):
        raise ValueError("unexpected binary header")
    off = 32
    textaddr = 0
    sections = {}
    starts = b""
    for _ in range(count):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == 0x19:
            _, _, seg, addr, _, _, _, _, _, nsects = struct.unpack_from("<II16s4Q3I", data, off)
            seg = seg.rstrip(b"\0").decode()
            if seg == "__TEXT":
                textaddr = addr
            for i in range(nsects):
                name, _, pos, n, p = struct.unpack_from("<16s16sQQI", data, off + 72 + 80*i)
                name = name.rstrip(b"\0").decode()
                if seg == "__TEXT" and n and p:
                    sections[name] = (pos, data[p:p+n])
        if cmd == 0x26:
            p, n = struct.unpack_from("<II", data, off+8)
            starts = data[p:p+n]
        off += size
    addr, text = sections["__text"]
    funcs = []
    pos, x, shift = textaddr, 0, 0
    for byte in starts:
        x |= (byte & 127) << shift
        if byte & 128:
            shift += 7
        else:
            if x == 0:
                break
            pos += x
            if addr <= pos < addr+len(text):
                funcs.append(pos)
            x, shift = 0, 0
    funcs.append(addr+len(text))
    return dict(sections={k: (len(b), fingerprint(b)) for k, (_, b) in sections.items()},
                functions=[(lo, hi-lo, fingerprint(text[lo-addr:hi-addr]))
                           for lo,hi in zip(funcs, funcs[1:])])


def shaders(path):
    data = path.read_bytes()
    if data[:4] != b"MTLB":
        raise ValueError("expected a Metal library")
    hashes = []
    for m in re.finditer(b"\xde\xc0\x17\x0b", data):
        n = struct.unpack_from("<I",data,m.start()+12)[0]
        block = data[m.start()+20:m.start()+20+n]
        if block.startswith(b"BC\xc0\xde") and len(block) == n:
            hashes.append((n,fingerprint(block)))
    return dict(library=fingerprint(data),programs=hashes)


def collect(dest, local=None):
    dev = Path(os.environ.get("DEVELOPER_DIR", "."))
    library = dev/"Platforms/iPhoneOS.platform/System/AssetRuntime/System/Library"
    rows = {}
    def add(name,path,alt,analyze=binary):
        target = path if local is None else local/alt
        try:
            r = analyze(target)
            print(name,len(r.get("functions",r.get("programs",[]))),flush=True)
            rows[name]=r
        except (ValueError, KeyError, OSError, struct.error) as e:
            print("Unavailable",name,type(e).__name__,flush=True)
    for name in ("actool","ibtoold"):
        add(name,dev/"usr/bin"/name,name)
    for name in ("AssetCatalogFoundation","AssetCatalogCocoaTouchFoundation"):
        add(name,dev.parent/"Frameworks/AssetRuntime"/(name+".framework")/name,"acr_"+name)
    for name in ("IconRendering","RenderBox","CoreThemeDefinition","CoreUI","CoreSVG","IconFoundation","IconServices"):
        bundle=library/"PrivateFrameworks"/(name+".framework")
        add(name,bundle/name,name+"_"+name)
        if name in ("IconRendering","RenderBox"):
            add(name+".metal",bundle/"Resources/default.metallib",
                ("XROS" if name=="IconRendering" else name)+"_default.metallib",shaders)
    for name in ("CoreGraphics","CoreImage","ColorSync","ImageIO"):
        add(name,library/"Frameworks"/(name+".framework")/name,"runtime_"+name)
    with gzip.open(dest,"wt") as stream:
        json.dump(rows,stream,separators=(",",":"))


if __name__=="__main__":
    collect(sys.argv[1], Path(sys.argv[2]) if len(sys.argv)>2 else None)
