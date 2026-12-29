// Mono calls cabs in Muck and The Signal State. Exercise both halves of the complex argument.
// clang -arch x86_64 -fno-builtin-cabs check_cabs.c -o /tmp/c && ./ocerz -native /tmp/c
#include <complex.h>
#include <stdio.h>

int main(void) {
    static const double cases[][3] = {
        {3, 4, 5}, {-5, 12, 13}, {0, -7.5, 7.5}, {-0.25, 0, 0.25}, {0, 0, 0}
    };
    double (*volatile magnitude)(double complex) = cabs; // keep the guest import even with optimization
    for (size_t i = 0; i < sizeof cases / sizeof cases[0]; ++i) {
        const double *v = cases[i];
        double r = magnitude(v[0] + v[1] * I);
        if (r != v[2]) {
            printf("cabs(%.17g, %.17g) returned %.17g, expected %.17g\n", v[0], v[1], r, v[2]);
            return 1;
        }
    }
    puts("cabs ok 5.0");
    return 0;
}
