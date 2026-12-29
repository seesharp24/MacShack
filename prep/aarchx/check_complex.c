// Compare with the native arm64 output using check_complex.py. Use -fno-builtin
// so the compiler leaves real libSystem imports, including creal and cimag.
#include <Accelerate/Accelerate.h>
#include <complex.h>
#include <math.h>
#include <unistd.h>
#include <stdio.h>

static double result[1024];
static unsigned count;
static void save(double _Complex z) {
    result[count++] = __real__ z;
    result[count++] = __imag__ z;
}

static void math_cases(double re, double im) {
    double _Complex d = __builtin_complex(re, im);
    float _Complex f = __builtin_complex((float)re, (float)im);
#define BOTH(fn) save(fn(d)); save(fn##f(f))
    BOTH(cabs); BOTH(cacos); BOTH(cacosh); BOTH(carg); BOTH(casin); BOTH(casinh);
    BOTH(catan); BOTH(catanh); BOTH(ccos); BOTH(ccosh); BOTH(cexp); BOTH(cimag);
    BOTH(clog); BOTH(conj); BOTH(cproj); BOTH(creal); BOTH(csin); BOTH(csinh);
    BOTH(csqrt); BOTH(ctan); BOTH(ctanh);
#undef BOTH
    save(cpow(d, 1.75 - 0.3125 * I));
    save(cpowf(f, 1.75f - 0.3125f * I));
}

// Include sparse BLAS calls with complex arguments in the middle of a
// signature, complex results, output pointers and arguments on the stack.
#define OK(call) do { \
    sparse_status status = (call); \
    if (status != SPARSE_SUCCESS) { \
        fprintf(stderr, "%s failed (%d)\n", #call, status); \
        return 1; \
    } \
} while (0)
#define SP(name, T) sparse_##name##_##T##_complex
#define SPARSE_CASES(T) \
static int sparse_##T(void) { \
    typedef T _Complex Z; \
    const Z alpha = 2 - 3 * I, x[] = {1 + I, 2 - I}, y[] = {1, 3 + I}; \
    const sparse_index indices[] = {0, 1}; \
    Z v[] = {1, -I}, b[] = {3, 2 * I}, c[4] = {0}; \
    save(SP(inner_product_dense, T)(2, x, indices, y, 1)); \
    save(SP(inner_product_sparse, T)(2, 2, x, indices, y, indices)); \
    SP(vector_add_with_scale_dense, T)(2, alpha, x, indices, v, 1); \
    save(v[0]); save(v[1]); \
    SP(matrix, T) a = SP(matrix_create, T)(2, 2), outer = NULL; \
    if (!a) return __LINE__; \
    OK(sparse_set_matrix_property(a, SPARSE_UPPER_TRIANGULAR)); \
    OK(SP(insert_entry, T)(a, 2 + I, 0, 0)); \
    OK(SP(insert_entry, T)(a, 1 - I, 0, 1)); \
    OK(SP(insert_entry, T)(a, 2, 1, 1)); \
    OK(sparse_commit(a)); \
    save(SP(matrix_trace, T)(a, 0)); \
    OK(SP(matrix_vector_product_dense, T)(CblasNoTrans, alpha, a, x, 1, v, 1)); \
    save(v[0]); save(v[1]); \
    OK(SP(vector_triangular_solve_dense, T)(CblasNoTrans, alpha, a, v, 1)); \
    save(v[0]); save(v[1]); \
    OK(SP(outer_product_dense, T)(2, 2, 2, alpha, x, 1, y, indices, &outer)); \
    save(SP(matrix_trace, T)(outer, 0)); \
    OK(SP(matrix_product_dense, T)(CblasColMajor, CblasNoTrans, 1, alpha, a, x, 2, b, 2)); \
    save(b[0]); save(b[1]); \
    OK(SP(matrix_product_sparse, T)(CblasColMajor, CblasNoTrans, alpha, a, outer, c, 2)); \
    for (int i = 0; i < 4; ++i) save(c[i]); \
    OK(SP(matrix_triangular_solve_dense, T)(CblasColMajor, CblasNoTrans, 1, alpha, a, b, 2)); \
    save(b[0]); save(b[1]); \
    OK(sparse_matrix_destroy(outer)); \
    OK(sparse_matrix_destroy(a)); \
    return 0; \
}
SPARSE_CASES(float)
SPARSE_CASES(double)

int main(void) {
    const double cases[][2] = {{3, 4}, {-1.25, 0.5}, {0.25, -2.5}, {-2, -0.0},
                               {0, 0}, {INFINITY, 1}, {NAN, -2}, {1e-20, -1e-25}};
    for (unsigned i = 0; i < sizeof cases / sizeof cases[0]; ++i)
        math_cases(cases[i][0], cases[i][1]);
    int rc = sparse_float();
    if (!rc) rc = sparse_double();
    if (rc) return rc;
    size_t len = count * sizeof(*result);
    return write(STDOUT_FILENO, result, len) != (ssize_t)len;
}
