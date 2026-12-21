// Decodes an LZFSE stream from stdin to stdout (scratch tool for comparing catalogs).
#include <stdio.h>
#include <stdlib.h>
#include "lzfse.h"
int main(int argc, char **argv) {
    size_t cap = 1 << 20, n = 0, r;
    unsigned char *in = malloc(cap);
    while ((r = fread(in + n, 1, cap - n, stdin)) > 0) { n += r; if (n == cap) in = realloc(in, cap *= 2); }
    size_t out_cap = (size_t)atol(argv[1]);
    unsigned char *out = malloc(out_cap);
    size_t m = lzfse_decode_buffer(out, out_cap, in, n, NULL);
    fwrite(out, 1, m, stdout);
    return m == 0;
}
