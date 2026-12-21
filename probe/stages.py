"""Compile each test in its own temp directory and retain intermediate PNGs when available."""
import os
import subprocess
import tempfile
import time
import sys
from pathlib import Path


def compile_icon(icon):
    dest = Path("out") / icon.stem
    dest.mkdir(parents=True)
    args = ["xcrun", "actool", str(icon), "--compile", str(dest), "--app-icon", icon.stem,
            "--platform", "iphoneos", "--minimum-deployment-target", "18.0",
            "--target-device", "iphone", "--target-device", "ipad",
            "--output-partial-info-plist", str(dest / "partial.plist"), "--output-format", "human-readable-text"]
    with tempfile.TemporaryDirectory(dir=dest) as tmp, (dest / "actool.log").open("w") as log:
        proc = subprocess.Popen(args, env=dict(os.environ, TMPDIR=str(Path(tmp).resolve()) + "/"),
                                stdout=log, stderr=subprocess.STDOUT)
        seen = set()
        while True:
            status = proc.poll()
            for png in Path(tmp).glob("*.png"):
                if png in seen:
                    continue
                try:
                    os.link(png, dest / f"stage{len(seen)}.png")
                    seen.add(png)
                except FileNotFoundError:
                    pass
            if status is not None:
                break
            time.sleep(.005)
    print(icon.stem, status, len(seen), flush=True)
    return status


if __name__ == "__main__":
    codes = [compile_icon(icon) for icon in sorted(Path(sys.argv[1] if len(sys.argv) > 1 else "probes19").glob("*.icon"))]
    if not codes or any(codes):
        raise SystemExit(1)
