Comparing AssetKit's catalogs with Apple's for the same probe icons.

1. Apple: the probe workflow uploads every `out/<probe>/Assets.car`.
2. AssetKit: copy `ProbeCompile.swift` into `Tests/AssetKitTests/` and run
   `PROBES=<dir of .icon> PROBES_OUT=<out dir> swift test -c release -Xswiftc -enable-testing --filter ProbeCompile`.
3. `python3 compare.py <apple out> <assetkit out>` compares every layered record (stacks, groups, colors, named
   gradients; facet identifiers resolved to names). `flatdiff.py` diffs the flat pre-rendered 1024 px icons; it needs
   `lzfsecat`, built from AssetKit's own LZFSE: `cc -O2 -I Sources/CLZFSE/include -o lzfsecat lzfsecat.c Sources/CLZFSE/*.c`.
4. `flatcmp.py A B [SET...]` compares two AssetKit builds' flat icons with Apple's over whole probe sets, and
   `column.py CAR[,CAR...] APPEARANCE X Y0 Y1 STEP` prints a column of pixels of one or more catalogs side by side.

For the RGB error and fraction of matching pixels in the flat renderer comparison, build `lzfsecat` as above
and run the following in this directory. Each Apple folder contains a folder per icon with its compiled catalog.
Use the same compiled icons for the base and candidate builds.

```sh
cc -O2 -fPIC -shared pixelstats.c -o pixelstats.so
python3 flatstats.py --match '^(px-|rim-|tint-srgb-)' \
  apple/run15/out ak/base-set15 apple/run16/out ak/base-set16 apple/run17/out ak/base-set17
```

The mean includes RGB only. A pixel counts toward a tolerance if all four channels are within that tolerance.
Run with no name filter to include every icon Apple compiled. A missing comparison catalog fails the run.

### Measuring flat icon dithering

Use Xcode 27.3 (27C47) and the set 19 generator. The input directory for the
measurement contains one subdirectory per compiled icon, as in the
[set 19 artifact](https://github.com/synistr/AssetKit/actions/runs/50813211784).
The measurement only needs gray-1 and gray-2. To regenerate from scratch,
run these two commands from the repository root on macOS.

```sh
python3 probe/make_probes19.py probes19
python3 probe/stages.py
```

With NumPy installed and lzfsecat built as above, run the following command
from the repository root on either Linux or macOS.

```sh
python3 probe/compare/measure_dither.py out Dither.dat
```

The measured file holds 32 × 32 RGB offsets followed by 127 × 127 shared
thresholds, each row in increasing x order. Its SHA-256 for the linked run is
`e603a4ebc7b90488b7e32db63bd414e1f13082c003d0a02cabcc27c21a78eb10`.
The measurement only uses final image values. No Apple runtime resources
or intermediate images are inputs. Validate with the other colors, both
ramps, and earlier probe sets.

### Reproducing the blend and SVG measurements

[Set 20](https://github.com/synistr/AssetKit/actions/runs/50817605618) tests every
blend name recognized by AssetKit on a group and on the upper of two layers.
Each column is a different source color. Rows use source opacity 1, 0.75,
0.5 and 0.25. For layers the lower layer has the same opacity as the upper.
The opacity probes also set the group's opacity to 0.5.

```sh
python3 probe/make_probes20.py probes20
python3 probe/stages.py probes20
```

The runner reports failure after compiling all 48 inputs because the set includes
negative cases. Apple's diagnostics list exactly ten valid modes. There should
be 31 catalogs and 17 logs rejecting an invalid blend mode. Use only inputs
with an Apple catalog for the pixel comparison.

The stops probe contains 16 uniform gradient swatches. To estimate the
sRGB green-channel bounds, measure green on the red and blue rows in the
light rendition. The middle of each strip avoids the icon rim. From this
directory with the catalog folder in `out`, run

```sh
python3 - <<'PY'
from pathlib import Path
import numpy as np
from flatdiff import flats
pixels = flats(Path("out/stops/Assets.car"))["UIAppearanceAny"]
green = np.frombuffer(pixels, np.uint8).reshape(1024, 1024, 4)[:, :, 1]
for row in [0, 2]:
    g = green[64 * row + 20:64 * row + 44, 384:640].mean()
    print(g, ((g / 255 + 0.055) / 1.055) ** 2.4)
PY
```

The means were 37.976 and 50.609. Truncating their linear values to four
decimal places gives 0.0193 and 0.0326. In linear sRGB the estimated lower
bound for green is 0.0193 R + 0.0326 B. Adding 1 − 0.0193 − 0.0326 to that
bound gives the upper limit. This is a measured approximation. The separate
gamma, colors, alpha, multi and neutrals panels test intermediate intensities,
mixed hues, partial opacity and multiple stops.

Use `--match '^(?!(gray-1|gray-2|stops)$)'` with the pixel comparison above
to exclude all three calibration inputs.
