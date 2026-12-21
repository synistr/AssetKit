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
