/* prints what the C23 names return; run on glibc and on gcompat, then diff */
#include <errno.h>
#include <inttypes.h>
#include <limits.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
long __isoc23_strtol(const char *, char **, int); long long __isoc23_strtoll(const char *, char **, int);
unsigned long __isoc23_strtoul(const char *, char **, int); unsigned long long __isoc23_strtoull(const char *, char **, int);
intmax_t __isoc23_strtoimax(const char *, char **, int); uintmax_t __isoc23_strtoumax(const char *, char **, int);
long __isoc23_wcstol(const wchar_t *, wchar_t **, int);
int __isoc23_sscanf(const char *, const char *, ...); int __isoc23_fscanf(FILE *, const char *, ...);
static char ones[8][80];
static void one(const char *s, int b)
{
	char *e; 
#define T(f, fmt) errno = 7; e = 0; { __typeof__(f(s, &e, b)) v = f(s, &e, b); int er = errno; printf("%s(\"%s\",%d)=" fmt " end=%td errno=%d\n", #f, s, b, v, e ? e - s : -1, er); f(s, 0, b); }
	T(__isoc23_strtol, "%ld") T(__isoc23_strtoll, "%lld") T(__isoc23_strtoul, "%lu") T(__isoc23_strtoull, "%llu")
	T(__isoc23_strtoimax, "%jd") T(__isoc23_strtoumax, "%ju")
}
int main(void)
{
	static const char *in[] = { "", " ", "0", "0b", "0B", "0b2", "0b101", "0B11x", "-0b101", "+0b1", " \t\n-0B10 ", "0b-1", "0b 1", "- 0b1", "--0b1", "00b1", "0b0b1", "0b12", "0b0", "-0b0", "0x1f", "0xb1", "0b1f", "077", "12", "-12", "z", "0x", "0xg", "99999999999999999999", "-99999999999999999999", "18446744073709551615", "-18446744073709551615", "9223372036854775808", "-9223372036854775808", "-9223372036854775809", 0 };
	static const int bases[] = { 0, 2, 8, 10, 16, 36 };
	size_t i, j; int n;
	static const int len[] = { 62, 63, 64, 65 };
	for (i = 0; in[i]; i++) for (j = 0; j < 6; j++) one(in[i], bases[j]);
	for (i = 0; i < 4; i++) for (n = 0; n < 4; n++) {
		char *p = ones[0]; p += sprintf(p, "%s0b", n & 1 ? "-" : "");
		for (j = 0; j < (size_t)len[i]; j++) *p++ = (n & 2) && j ? '0' : '1';
		*p = 0; one(ones[0], 0); one(ones[0], 2);
	}
	return 0;
}
