// BGRA totals: RGB absolute error and the number of pixels with max error 0, <=1 and <=2.
#include <stdint.h>
#include <stdlib.h>

void measure(const uint8_t *a, const uint8_t *b, size_t n, uint64_t *totals) {
    for (size_t i = 0; i < n; i += 4) {
        int peak = abs(a[i + 3] - b[i + 3]);
        for (size_t channel = i; channel < i + 3; channel++) {
            int error = abs(a[channel] - b[channel]);
            totals[0] += error;
            if (error > peak) peak = error;
        }
        totals[1] += peak == 0;
        totals[2] += peak <= 1;
        totals[3] += peak <= 2;
    }
}
