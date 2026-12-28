/* structures and constants that differ between glibc and musl; the same output is wanted */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <ftw.h>
#include <iconv.h>
#include <locale.h>
#include <pthread.h>
#include <regex.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wctype.h>
static void m(const char *p, const char *s, int cf, int ef, size_t n, int so, int eo)
{
	regex_t r; struct { regmatch_t m[12]; int guard[4]; } u; char err[80];
	memset(&u, 0x55, sizeof(u)); int e = regcomp(&r, p, cf);
	if (e) { regerror(e, &r, err, sizeof(err)); printf("%s: comp %d\n", p, e); return; }
	u.m[0].rm_so = so; u.m[0].rm_eo = eo;
	e = regexec(&r, s, n, n ? u.m : NULL, ef); printf("%s %d nsub %zu:", p, e, r.re_nsub);
	for (size_t i = 0; !e && i < n; i++) printf(" %d-%d", (int) u.m[i].rm_so, (int) u.m[i].rm_eo);
	printf(" guard %d next %d\n", u.guard[0] == 0x55555555, n < 12 ? u.m[n].rm_so == 0x55555555 : 1); regfree(&r);
}
static int cnt[8]; static int depth;
static int f1(const char *p, const struct stat *s, int t, struct FTW *l) { cnt[t & 7]++; if (depth) { int d = depth; depth = 0; nftw("/w/n1/b", f1, 5, FTW_PHYS); depth = d - 1; } return 0; }
static int f2(const char *p, const struct stat *s, int t) { cnt[t & 7]++; return 0; }
static int f3(const char *p, const struct stat *s, int t, struct FTW *l) { return t == FTW_SL ? 77 : 0; }
static void show(const char *w, int r) { printf("%s %d:", w, r); for (int i = 0; i < 8; i++) { printf(" %d", cnt[i]); cnt[i] = 0; } puts(""); }
static pthread_mutex_t rec = PTHREAD_RECURSIVE_MUTEX_INITIALIZER_NP, chk = PTHREAD_ERRORCHECK_MUTEX_INITIALIZER_NP, ada = PTHREAD_ADAPTIVE_MUTEX_INITIALIZER_NP, nor = PTHREAD_MUTEX_INITIALIZER;
static void *other(void *a) { return (void *)(long) pthread_mutex_trylock(a); }
static int from_other(pthread_mutex_t *x) { pthread_t t; void *r; pthread_create(&t, 0, other, x); pthread_join(t, &r); return (int)(long) r; }
static void conv(const char *to, const char *from, char *in, size_t n) { iconv_t c = iconv_open(to, from); char out[64], *o = out; size_t ol = sizeof(out); if (c == (iconv_t) -1) { printf("%s none\n", to); return; } size_t r = iconv(c, &in, &n, &o, &ol); printf("%s %d:", to, r == (size_t) -1); for (char *q = out; q < o; q++) printf(" %02x", *q & 255); puts(""); iconv_close(c); }
int main(void)
{
	alarm(20); setlocale(LC_ALL, "C.UTF-8");
	m("a(b)?(c)", "xxabcab", REG_EXTENDED, 0, 5, 0, 0); m("a(b)?(c)", "xxac", REG_EXTENDED, 0, 12, 0, 0); m("b*", "abc", 0, 0, 1, 0, 0); m("x", "abc", 0, 0, 3, 0, 0);
	m("^b", "abc", 0, REG_NOTBOL, 1, 0, 0); m("c$", "abc", 0, REG_NOTEOL, 1, 0, 0); m("b", "abc", REG_NOSUB, 0, 2, 7, 8); m("b", "abc", 0, 0, 0, 0, 0); m("B", "abc", REG_ICASE, 0, 1, 0, 0);
	m("b", "abcb", 0, REG_STARTEND, 1, 2, 4); m("^c", "abcb", 0, REG_STARTEND, 1, 2, 4); m("^c", "abcb", 0, REG_STARTEND | REG_NOTBOL, 1, 2, 4); m("c$", "abcb", 0, REG_STARTEND, 2, 0, 3); m("(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)", "abcdefghij", REG_EXTENDED, 0, 12, 0, 0); m("a\\(", "a", 0, 0, 1, 0, 0);
	mkdir("/w", 0755); mkdir("/w/n1", 0755); mkdir("/w/n1/b", 0755); mkdir("/w/n1/b/c", 0755); close(creat("/w/n1/b/f", 0644)); close(creat("/w/n1/g", 0644)); symlink("nowhere", "/w/n1/l"); symlink("g", "/w/n1/k");
	show("phys", nftw("/w/n1", f1, 5, FTW_PHYS)); show("follow", nftw("/w/n1", f1, 5, 0)); show("depth", nftw("/w/n1", f1, 5, FTW_PHYS | FTW_DEPTH)); show("nftw64", nftw64("/w/n1", (void *) f1, 5, FTW_PHYS)); show("ftw", ftw("/w/n1", f2, 5)); printf("stop %d\n", nftw("/w/n1", f3, 5, FTW_PHYS)); depth = 2; show("nested", nftw("/w/n1", f1, 5, FTW_PHYS)); printf("none %d %d\n", nftw("/w/none", f1, 5, 0), errno);
	printf("rec %d %d", pthread_mutex_lock(&rec), pthread_mutex_lock(&rec)); printf(" other %d", from_other(&rec)); printf(" %d", pthread_mutex_unlock(&rec)); printf(" other %d", from_other(&rec)); printf(" %d %d\n", pthread_mutex_unlock(&rec), pthread_mutex_unlock(&rec));
	printf("chk %d", pthread_mutex_lock(&chk)); printf(" %d", pthread_mutex_lock(&chk) == EDEADLK); printf(" %d", pthread_mutex_unlock(&chk)); printf(" %d\n", pthread_mutex_unlock(&chk) == EPERM);
	printf("ada %d", pthread_mutex_lock(&ada)); printf(" %d", pthread_mutex_trylock(&ada) == EBUSY); printf(" %d\n", pthread_mutex_unlock(&ada)); printf("nor %d", pthread_mutex_lock(&nor)); printf(" %d", pthread_mutex_trylock(&nor) == EBUSY); printf(" %d\n", pthread_mutex_unlock(&nor));
	char *av[] = { "p", "file", "-a", "x", "-b", "val", "y", "--", "-c", NULL }; int c; while ((c = getopt(9, av, "ab:c")) != -1) printf("opt %c %s;", c, optarg ? optarg : ""); printf(" ind %d:", optind); for (int i = 0; i < 9; i++) printf(" %s", av[i]); puts("");
	char *aw[] = { "p", "-a", "file", "-b", "v", NULL }; optind = 0; while ((c = getopt(5, aw, "+ab:")) != -1) printf("opt %c;", c); printf(" ind %d\n", optind);
	char *ax[] = { "p", "f", "-q", "-b", NULL }; optind = 0; opterr = 0; while ((c = getopt(4, ax, ":b:")) != -1) printf("opt %c %c;", c, optopt); printf(" ind %d\n", optind);
	setenv("POSIXLY_CORRECT", "1", 1); char *ay[] = { "p", "f", "-a", NULL }; optind = 0; printf("posix %d ind %d\n", getopt(3, ay, "a"), optind); unsetenv("POSIXLY_CORRECT");
	conv("UTF-16LE", "UTF-8", "aé", 3); conv("ISO-8859-1//TRANSLIT", "UTF-8", "aé", 3); conv("ASCII//IGNORE", "UTF-8", "ab", 2); conv("EUC-JP//TRANSLIT", "UTF-8", "日", 3); conv("NOSUCH//IGNORE", "UTF-8", "", 0);
	struct { struct sched_param p; int g[3]; } sp = { { 9 }, { 1, 2, 3 } }; printf("sched %d", sched_getscheduler(0)); printf(" %d %d %d\n", sched_getparam(0, &sp.p), sp.p.sched_priority, sp.g[0] == 1 && sp.g[2] == 3);
	sp.p.sched_priority = 5; printf("set %d", sched_setscheduler(0, SCHED_FIFO, &sp.p)); sp.p.sched_priority = 0; printf(" %d %d", sched_getscheduler(0), sched_getparam(0, &sp.p)); printf(" %d\n", sp.p.sched_priority);
	locale_t l = duplocale(LC_GLOBAL_LOCALE); printf("dup %d", l != NULL); locale_t l2 = duplocale(l), old = uselocale(l2); printf(" %d %d %d\n", l2 != NULL, old == LC_GLOBAL_LOCALE, iswalpha_l(0xe9, l) != 0); uselocale(old); freelocale(l2); freelocale(l);
	return 0;
}
