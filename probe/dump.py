#!/usr/bin/env python3
"""What actool wrote for each probe: per appearance the icon stack's children and record lengths, and each
group's layer fill (with the color or gradient behind the name)."""
import struct, sys
from pathlib import Path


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
    out, p = {}, 0
    while p + 8 <= len(data):
        tag, ln = struct.unpack("<II", data[p:p + 8])
        out[tag] = data[p + 8:p + 8 + ln]
        p += 8 + ln
    return out


def describe(path):
    bom = Bom(path.read_bytes())
    kf = bom.block(bom.vars["KEYFORMAT"])
    n = struct.unpack("<I", kf[8:12])[0]
    attrs = struct.unpack(f"<{n}I", kf[12:12 + 4 * n])
    names = {}
    for k, v in bom.tree("FACETKEYS"):
        cnt = struct.unpack("<H", v[4:6])[0]
        names[dict(struct.unpack("<HH", v[6 + 4 * i:10 + 4 * i]) for i in range(cnt)).get(17)] = k.decode()
    appearances = {struct.unpack("<H", v[:2])[0]: k.decode() for k, v in bom.tree("APPEARANCEKEYS") or []}
    facets, rows = {}, []
    for k, v in bom.tree("RENDITIONS"):
        key = dict(zip(attrs, struct.unpack(f"<{len(k) // 2}H", k)))
        layout = struct.unpack("<H", v[36:38])[0]
        tvl_len = struct.unpack("<I", v[168:172])[0]
        entries, body = tvl(v[184:184 + tvl_len]), v[184 + tvl_len:]
        name = names.get(key.get(17), "?")
        if layout == 1009:  # color: 'RLOC', version, color space, count, doubles
            space, count = struct.unpack("<II", body[8:16])
            facets[name] = f"color space {space & 255} {[round(c, 4) for c in struct.unpack(f'<{count}d', body[16:16 + 8 * count])]}"
        elif layout == 1021:  # named gradient: its stop color names
            stops = [part.decode() for part in body[36:].split(b"\0") if b"/" in part]
            facets[name] = "gradient of " + " and ".join(s[s.index(next(c for c in s if c.isalpha())):] for s in stops)
        elif layout in (1019, 1020):
            refs, data, p = [], entries[0x3f4], 0
            while (p := data.find(b"\x01\x00\x55\x00\x02\x00", p)) >= 0:
                part, _, ident = struct.unpack("<HHH", data[p + 6:p + 12])
                refs.append(names.get(ident, "?"))
                p += 16
            rows.append((appearances.get(key.get(7), "any"), layout, name, refs, entries))
    lines = []
    for appearance, layout, name, refs, entries in sorted(rows, key=lambda r: (r[0], r[1], r[2])):
        if layout == 1019:
            lines.append(f"  {appearance:21} stack: {' + '.join(refs)} | 0x3fc {len(entries[0x3fc])} 0x3fd {len(entries[0x3fd])} "
                         f"0x3fe {len(entries[0x3fe])} bytes")
        else:
            fill = entries[0x3fc]
            fill_name = fill[20:].split(b"\0")[0].decode() if len(fill) > 21 else ""
            lines.append(f"  {appearance:21} group {name}: layer fill "
                         + (f"{fill_name} = {facets.get(fill_name, '?')}" if fill_name else "none") + f" | 0x3fc {fill.hex()}")
    lines.append("  facets: " + "; ".join(f"{name.split('/')[-1]} = {text}" for name, text in sorted(facets.items())))
    return lines


for folder in sorted(Path(sys.argv[1]).iterdir()):
    car = folder / "Assets.car"
    print(folder.name)
    if not car.exists():
        print("  no Assets.car:", (folder / "actool.log").read_text()[-600:] if (folder / "actool.log").exists() else "")
        continue
    try:
        print("\n".join(describe(car)))
    except Exception as error:  # one unreadable catalog should not hide the others
        print(f"  could not read: {type(error).__name__}: {error}")
