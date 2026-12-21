/* Probe 16-to-8 rounding in the same resolution and format as an iPhone icon.
   The measurements are public vImage calls on synthetic data. */
#include <Accelerate/Accelerate.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { W = 1024, H = 1024, T = 127, A = 4*W*H };
static uint16_t src[A], lo[A], hi[A];
static uint8_t dst[A];
static const int options = kvImageConvert_DitherOrderedReproducible | kvImageConvert_OrderedUniformBlue;

static void convert(void) {
    vImage_Buffer in = {src,H,W,8*W}, out = {dst,H,W,4*W};
    long err = vImageConvert_ARGB16UtoARGB8888_dithered(&in, &out, options, NULL, 0);
    if (err) { fprintf(stderr, "vImage %ld\n", err); exit(1); }
}
static void save(const char *file, const void *p, size_t n) {
    FILE *f = fopen(file, "wb");
    if (!f || fwrite(p, 1, n, f) != n || fclose(f)) exit(2);
}
static unsigned base(int i) {
    unsigned x = i/4 % W, y = i/(4*W);
    return (32*(y/T) + 4*(x/T) + (i%4))%255;
}
int main(void) {
    printf("dither options %#x\n", options);
    for (int i=0; i<A; ++i) src[i]=128;
    convert();
    int channels=0, spatial=0;
    for (int i=0; i<A; ++i) {
        channels += dst[i]!=dst[i/4*4];
        int x=(i/4%W)%T, y=(i/(4*W))%T;
        spatial += dst[i]!=dst[4*(y*W+x)+i%4];
    }
    printf("channel discrepancies %d, period discrepancies %d\n", channels, spatial);
    for (int i=0; i<A; ++i) { lo[i]=0; hi[i]=257; }
    for (int j=0; j<9; ++j) {
        for (int i=0; i<A; ++i) src[i]=257*base(i)+(lo[i]+hi[i])/2;
        convert();
        for (int i=0; i<A; ++i) {
            uint16_t k=(lo[i]+hi[i])/2;
            if (dst[i]>base(i)) hi[i]=k;
            else lo[i]=k;
        }
    }
    save("out/thresholds.u16",hi,sizeof(hi));
    int wrong=0;
    for (int i=0; i<A; ++i) {
        int x=(i/4%W)%T, y=(i/(4*W))%T;
        wrong += hi[i]!=hi[4*(y*W+x)];
    }
    printf("threshold differences across levels: %d / %d\n",wrong,A);
    uint32_t v=134637;
    for (int i=0; i<A; ++i) {
        v=v*1664525u+1013904223u;
        src[i]=v>>16;
    }
    convert();
    wrong=0;
    for (int i=0; i<A; ++i) {
        int x=(i/4%W)%T, y=(i/(4*W))%T;
        wrong += dst[i] != src[i]/257+(src[i]%257>=hi[4*(y*W+x)]);
    }
    printf("validation mismatches with one threshold per phase: %d / %d\n",wrong,A);
    save("out/validation.u8",dst,sizeof(dst));
}
