#!/usr/bin/env python3
"""Mean and largest pixel difference of the flat pre-rendered app icon (1024 px, iPhone) per appearance between
Apple's and AssetKit's Assets.car. Usage: flatdiff.py APPLE_DIR ASSETKIT_DIR names..."""
import struct, subprocess, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from compare import Bom

LZ = str(Path(__file__).parent / "lzfsecat")


def flats(path):
    bom = Bom(path.read_bytes())
    kf = bom.block(bom.vars["KEYFORMAT"])
    n = struct.unpack("<I", kf[8:12])[0]
    attrs = struct.unpack(f"<{n}I", kf[12:12 + 4 * n])
    appearances = {struct.unpack("<H", v[:2])[0]: k.decode() for k, v in bom.tree("APPEARANCEKEYS") or []}
    out = {}
    for k, v in bom.tree("RENDITIONS"):
        key = dict(zip(attrs, struct.unpack(f"<{len(k) // 2}H", k)))
        if key.get(2) != 220 or key.get(15) != 1:
            continue
        # A gray flat icon can have both GA8 and a 16-bit companion.
        if v[24:28] == b"61AG":
            continue
        stride = 2 if v[24:28] == b" 8AG" else 4
        width, height = struct.unpack("<II", v[12:20])
        tvl_len = struct.unpack("<I", v[168:172])[0]
        body = v[184 + tvl_len:]
        assert body[:4] == b"MLEC", body[:4]
        chunks = struct.unpack("<I", body[12:16])[0]
        p, pixels = 16, b""
        for _ in range(chunks):
            assert body[p:p + 4] == b"KCBC"
            rows, size = struct.unpack("<II", body[p + 12:p + 20])
            pixels += subprocess.run([LZ, str(rows * width * stride)], input=body[p + 20:p + 20 + size],
                                     capture_output=True, check=True).stdout
            p += 20 + size
        assert len(pixels) == width * height * stride
        if stride == 2:
            rgba = bytearray(width * height * 4)
            rgba[::4] = rgba[1::4] = rgba[2::4] = pixels[::2]
            rgba[3::4] = pixels[1::2]
            pixels = bytes(rgba)
        out[appearances.get(key.get(7), "UIAppearanceLight")] = pixels
    return out


def main():
    apple, ours = Path(sys.argv[1]), Path(sys.argv[2])
    for name in sys.argv[3:]:
        a, b = flats(apple / name / "Assets.car"), flats(ours / name / "Assets.car")
        parts = []
        for appearance in sorted(a):
            x, y = a[appearance], b.get(appearance)
            if y is None or len(x) != len(y):
                parts.append(f"{appearance}: missing")
                continue
            diffs = [abs(p - q) for p, q in zip(x, y)]
            parts.append(f"{appearance.replace('UIAppearance', '').replace('ISAppearance', '')} mean {sum(diffs) / len(diffs):.2f} max {max(diffs)}")
        print(f"{name:36s} " + "; ".join(parts))


if __name__ == "__main__":
    main()
