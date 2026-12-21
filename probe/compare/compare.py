#!/usr/bin/env python3
"""Compare the layered Icon Composer records of two Assets.car files (Apple's and AssetKit's) per probe: icon
stacks, groups, colors and named gradients, with facet identifiers replaced by facet names. The flat pre-rendered
images and the layer image are left out. Usage: compare.py APPLE_DIR ASSETKIT_DIR [names...]"""
import struct, sys
from pathlib import Path

LAYERED = {1009: "color", 1019: "stack", 1020: "group", 1021: "gradient"}


class Bom:
    def __init__(self, data):
        self.d = data
        _, _, index_off, _, vars_off, _ = struct.unpack(">IIIIII", data[8:32])
        count = struct.unpack(">I", data[index_off:index_off + 4])[0]
        self.blocks = [struct.unpack(">II", data[index_off + 4 + 8 * i:index_off + 12 + 8 * i]) for i in range(count)]
        self.vars = {}
        n = struct.unpack(">I", data[vars_off:vars_off + 4])[0]
        p = vars_off + 4
        for _ in range(n):
            idx, ln = struct.unpack(">IB", data[p:p + 5])
            self.vars[data[p + 5:p + 5 + ln].decode()] = idx
            p += 5 + ln

    def block(self, i):
        off, ln = self.blocks[i]
        return self.d[off:off + ln]

    def tree(self, name):
        if name not in self.vars:
            return
        t = self.block(self.vars[name])
        node = self.block(struct.unpack(">I", t[8:12])[0])
        while struct.unpack(">H", node[:2])[0] == 0:
            node = self.block(struct.unpack(">I", node[12:16])[0])
        while True:
            _, count, fwd, _ = struct.unpack(">HHII", node[:12])
            for i in range(count):
                v, k = struct.unpack(">II", node[12 + 8 * i:20 + 8 * i])
                yield self.block(k), self.block(v)
            if not fwd:
                break
            node = self.block(fwd)


def tvl(data):
    out, p = [], 0
    while p + 8 <= len(data):
        tag, ln = struct.unpack("<II", data[p:p + 8])
        out.append((tag, data[p + 8:p + 8 + ln]))
        p += 8 + ln
    return out


def records(path):
    bom = Bom(path.read_bytes())
    kf = bom.block(bom.vars["KEYFORMAT"])
    n = struct.unpack("<I", kf[8:12])[0]
    attrs = struct.unpack(f"<{n}I", kf[12:12 + 4 * n])
    names = {}
    for k, v in bom.tree("FACETKEYS"):
        cnt = struct.unpack("<H", v[4:6])[0]
        names[dict(struct.unpack("<HH", v[6 + 4 * i:10 + 4 * i]) for i in range(cnt)).get(17)] = k.decode(errors="replace")
    appearances = {struct.unpack("<H", v[:2])[0]: k.decode() for k, v in bom.tree("APPEARANCEKEYS") or []}
    out = {}
    for k, v in bom.tree("RENDITIONS"):
        key = dict(zip(attrs, struct.unpack(f"<{len(k) // 2}H", k)))
        layout = struct.unpack("<H", v[36:38])[0]
        if layout not in LAYERED:
            continue
        tvl_len = struct.unpack("<I", v[168:172])[0]
        entries, body = tvl(v[184:184 + tvl_len]), v[184 + tvl_len:]
        name = names.get(key.get(17), "?").split("_Assets/")[-1].split("/")[-1]
        lines = [f"header {v[:36].hex()} {v[38:168].hex()}"]
        for tag, data in entries:
            if tag == 0x3f4:  # child references: replace each identifier by its facet name
                text, p = data.hex(), 0
                refs = []
                while (p := data.find(b"\x01\x00\x55\x00\x02\x00", p)) >= 0:
                    part, _, ident = struct.unpack("<HHH", data[p + 6:p + 12])
                    refs.append(f"{part}:{names.get(ident, '?').split('_Assets/')[-1].split('/')[-1]}")
                    data = data[:p + 10] + b"\0\0" + data[p + 12:]
                    p += 16
                lines.append(f"0x3f4 {data.hex()} refs {refs}")
            else:
                lines.append(f"{tag:#x} {data.hex()}")
        lines.append(f"body {body.hex()}")
        appearance = appearances.get(key.get(7), "any")
        out[(LAYERED[layout], name, appearance)] = "\n".join(lines).replace(
            path.parent.name.encode().hex(), "<icon>")
    return out


def main():
    apple, ours = Path(sys.argv[1]), Path(sys.argv[2])
    names = sys.argv[3:] or sorted(p.name for p in ours.iterdir() if (p / "Assets.car").exists())
    same = 0
    for name in names:
        a, b = apple / name / "Assets.car", ours / name / "Assets.car"
        if not a.exists() or not b.exists():
            print(f"{name}: missing {'Apple' if not a.exists() else 'AssetKit'} catalog")
            continue
        ra, rb = records(a), records(b)
        diffs = []
        for key in sorted(set(ra) | set(rb)):
            if ra.get(key) != rb.get(key):
                diffs.append((key, ra.get(key), rb.get(key)))
        if not diffs:
            same += 1
            continue
        print(f"{name}: {len(diffs)} records differ")
        for key, x, y in diffs[:6]:
            print(f"  {key}")
            for lx, ly in zip((x or "(none)").splitlines(), (y or "(none)").splitlines()):
                if lx != ly:
                    print(f"    apple    {lx[:300]}\n    assetkit {ly[:300]}")
    print(f"{same} of {len(names)} catalogs have the same layered records")


if __name__ == "__main__":
    main()
