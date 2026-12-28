/* the functions that the bundled apps of QTS use; prints the same on glibc and gcompat */
#define _GNU_SOURCE
#include <errno.h>
#include <locale.h>
#include <pthread.h>
#include <regex.h>
#include <semaphore.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <shadow.h>
#include <wchar.h>
#include <utmp.h>
long long __isoc23_strtoll_l(const char *, char **, int, locale_t);
unsigned long long __isoc23_strtoull_l(const char *, char **, int, locale_t);
#include <utmpx.h>

static void re(const char *p, const char *s, int start)
{
	struct re_pattern_buffer b;
	const char *e;

	memset(&b, 0, sizeof(b));
	e = re_compile_pattern(p, strlen(p), &b);
	if (e != NULL) { printf("re %s: error\n", p); return; }
	printf("re %s on %s at %d: %d\n", p, s, start, re_match(&b, s, strlen(s), start, NULL));
	regfree(&b);
}
static sem_t sem;
static void *post(void *a) { usleep(300000); sem_post(&sem); return a; }
static void wait_for(clockid_t c, long ms, const char *what)
{
	struct timespec t, a, b; int r, e; long took;
	clock_gettime(c, &t); clock_gettime(CLOCK_MONOTONIC, &a);
	t.tv_nsec += ms % 1000 * 1000000L; t.tv_sec += ms / 1000;
	if (t.tv_nsec >= 1000000000L) { t.tv_nsec -= 1000000000L; t.tv_sec++; }
	errno = 0; r = sem_clockwait(&sem, c, &t); e = errno;
	clock_gettime(CLOCK_MONOTONIC, &b);
	took = (b.tv_sec - a.tv_sec) * 1000 + (b.tv_nsec - a.tv_nsec) / 1000000;
	printf("sem %s: %d %s after %ld00 ms\n", what, r, r ? strerror(e) : "", (took + 20) / 100);
}
int main(void)
{
	const char *p[] = { "^usb:.*$", "usb:", "^ptpip:.*", "a+b", "a\\+b", "a?b", "[+?]+x", "\\(a\\|b\\)+c", "+a", "\\(+a\\)", "a*", "x\\{2\\}", "[]a]*b", "[^]a]+", "^+a", "b", "[a", "a\\|bc", "\\", "" };
	const char *s[] = { "usb:001,002", "ptpip:x", "aaab", "a+b", "abababc", "+?+x", "]a]b", "+a", "x{2}", "zz", "" };
	for (size_t i = 0; i < sizeof(p) / sizeof(*p); i++) for (size_t j = 0; j < sizeof(s) / sizeof(*s); j++) { re(p[i], s[j], 0); if (strlen(s[j]) > 2) re(p[i], s[j], 2); }
	re("a", "abc", 9); re("a", "abc", -1);
	sem_init(&sem, 0, 0);
	wait_for(CLOCK_MONOTONIC, 500, "monotonic"); wait_for(CLOCK_MONOTONIC, 1700, "monotonic long"); wait_for(CLOCK_REALTIME, 300, "realtime"); wait_for(CLOCK_MONOTONIC, 0, "now");
	sem_post(&sem); wait_for(CLOCK_MONOTONIC, 0, "past but free");
	pthread_t t; pthread_create(&t, NULL, post, NULL); wait_for(CLOCK_MONOTONIC, 2500, "posted"); pthread_join(t, NULL);
	struct timespec bad = { 1, 1000000000L }; errno = 0; printf("sem bad: %d", sem_clockwait(&sem, CLOCK_MONOTONIC, &bad)); printf(" %d\n", errno == EINVAL);
	errno = 0; printf("sem clock: %d", sem_clockwait(&sem, CLOCK_PROCESS_CPUTIME_ID, &bad)); printf(" %d\n", errno == EINVAL);
	struct { struct utmpx u; char guard[32]; } u; struct utmp in; memset(&in, 7, sizeof(in)); memset(&u, 1, sizeof(u)); getutmpx(&in, &u.u);
	printf("utmp %zu %d guard %d\n", sizeof(in), memcmp(&in, &u.u, sizeof(in)), u.guard[0]);
	struct tm tm = { .tm_year = 126, .tm_mon = 11, .tm_mday = 27, .tm_isdst = -1 }; printf("timelocal %ld\n", (long)timelocal(&tm));
	printf("strtol_l %lld %llu\n", __isoc23_strtoll_l("0b101", NULL, 0, (locale_t)0 ? 0 : newlocale(LC_ALL_MASK, "C", 0)), __isoc23_strtoull_l("0x1f", NULL, 0, newlocale(LC_ALL_MASK, "C", 0)));
	const wchar_t *w[] = { L"0b101", L" -0b11x", L"0b2", L"0x1f", L"+0B1111111111111111111111111111111111111111111111111111111111111111", L"-0b1", L"017", L"0b", L"", L"  zz" };
	for (size_t i = 0; i < sizeof(w) / sizeof(*w); i++) for (int b = 0; b < 3; b += 2) { wchar_t *e; errno = 0; long long v = wcstoll(w[i], &e, b); int x = errno; printf("wcs %zu base %d: %lld rest %zu %d", i, b, v, wcslen(e), x); errno = 0; unsigned long u = wcstoul(w[i], &e, b); printf(" / %lu rest %zu %d\n", u, wcslen(e), errno); }
	const char *l[] = { "root:$6$x:1:2:3:4:5:6:7", "a:b:::::::", "a:b:1:2:3:4:5:6:", "a:b:1", "a:b:1:2:3:4:5:6:7:8", "a:b:x:::::", "", ":::::::::", "a:*:19000:0:99999:7:::\n" };
	for (size_t i = 0; i < sizeof(l) / sizeof(*l); i++) { struct spwd *q = sgetspent(l[i]); if (q) printf("sp %zu %s %s %ld %ld %ld %ld %ld %ld %ld\n", i, q->sp_namp, q->sp_pwdp, q->sp_lstchg, q->sp_min, q->sp_max, q->sp_warn, q->sp_inact, q->sp_expire, (long)q->sp_flag); else printf("sp %zu none\n", i); }
	free_sized(malloc(10), 10); free_aligned_sized(aligned_alloc(64, 128), 64, 128); puts("free ok");
	return 0;
}
