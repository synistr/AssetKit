Comparing AssetKit's catalogs with Apple's for the same probe icons.

1. Apple: the probe workflow uploads every `out/<probe>/Assets.car`.
2. AssetKit: copy `ProbeCompile.swift` into `Tests/AssetKitTests/` and run
   `PROBES=<dir of .icon> PROBES_OUT=<out dir> swift test -c release -Xswiftc -enable-testing --filter ProbeCompile`.
3. `python3 compare.py <apple out> <assetkit out>` compares every layered record (stacks, groups, colors, named
   gradients; facet identifiers resolved to names). `flatdiff.py` diffs the flat pre-rendered 1024 px icons; it needs
   `lzfsecat`, built from AssetKit's own LZFSE: `cc -O2 -I Sources/CLZFSE/include -o lzfsecat lzfsecat.c Sources/CLZFSE/*.c`.
4. `flatcmp.py A B [SET...]` compares two AssetKit builds' flat icons with Apple's over whole probe sets, and
   `column.py CAR[,CAR...] APPEARANCE X Y0 Y1 STEP` prints a column of pixels of one or more catalogs side by side.
