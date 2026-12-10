/* Runner-only glibc forwarding for the audited algorithm's ordinary imports.
 * No recognition, liveness, authorization or result function is replaced. */
#include <stddef.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

#define REAL(ret, name, args) extern ret host_##name args; \
    __asm__(".symver host_" #name "," #name "@GLIBC_2.17")

REAL(void *, malloc, (size_t));
REAL(void, free, (void *));
REAL(void *, memcpy, (void *, const void *, size_t));
REAL(void *, memset, (void *, int, size_t));
REAL(int, memcmp, (const void *, const void *, size_t));
REAL(int, vsnprintf, (char *, size_t, const char *, va_list));
REAL(void, qsort, (void *, size_t, size_t, int (*)(const void *, const void *)));
REAL(int, __cxa_atexit, (void (*)(void *), void *, void *));
REAL(void, __cxa_finalize, (void *));
REAL(void, __stack_chk_fail, (void));
REAL(double, pow, (double, double));
REAL(double, ldexp, (double, int));
REAL(double, exp, (double));
REAL(double, log, (double));
REAL(double, modf, (double, double *));
REAL(double, sin, (double));
REAL(double, cos, (double));
REAL(void, sincos, (double, double *, double *));
REAL(void, sincosf, (float, float *, float *));

void *malloc(size_t n) { return host_malloc(n); }
void free(void *p) { host_free(p); }
void *memcpy(void *d, const void *s, size_t n) { return host_memcpy(d, s, n); }
void *memset(void *d, int v, size_t n) { return host_memset(d, v, n); }
int memcmp(const void *a, const void *b, size_t n) { return host_memcmp(a, b, n); }
int vsnprintf(char *d, size_t n, const char *f, va_list a) { return host_vsnprintf(d, n, f, a); }
void qsort(void *p, size_t n, size_t s, int (*c)(const void *, const void *)) { host_qsort(p, n, s, c); }
int __cxa_atexit(void (*f)(void *), void *a, void *d) { return host___cxa_atexit(f, a, d); }
void __cxa_finalize(void *d) { host___cxa_finalize(d); }
__attribute__((noreturn)) void __stack_chk_fail(void) { host___stack_chk_fail(); abort(); }
double pow(double a, double b) { return host_pow(a, b); }
double ldexp(double a, int b) { return host_ldexp(a, b); }
double exp(double a) { return host_exp(a); }
double log(double a) { return host_log(a); }
double modf(double a, double *b) { return host_modf(a, b); }
double sin(double a) { return host_sin(a); }
double cos(double a) { return host_cos(a); }
void sincos(double a, double *s, double *c) { host_sincos(a, s, c); }
void sincosf(float a, float *s, float *c) { host_sincosf(a, s, c); }
/* Logging is intentionally discarded; it is not a biometric result. */
int __android_log_print(int priority, const char *tag, const char *format, ...) {
    (void)priority; (void)tag; (void)format;
    return 0;
}
