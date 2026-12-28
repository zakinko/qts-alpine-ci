#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <dirent.h>
#include <errno.h>
#include <glob.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
static void show(const char *n, int r, glob_t *g)
{
	printf("%s: rc %d n %zu:", n, r, r ? 0 : g->gl_pathc);
	for (size_t i = 0; !r && i < g->gl_pathc && i < 8; i++)
		printf(" [%s]", g->gl_pathv[i]);
	puts("");
}
int main(void)
{
	glob_t g; int r = 0;
	const char *a[] = {"/bin/cp", "-a", "/t.gl/*", "/no/such dir", "x{1,2}", "", "/t.gl/{a,c}", "/t.gl/.*"};
	int f = GLOB_NOSORT | GLOB_NOCHECK | GLOB_APPEND | GLOB_ALTDIRFUNC | GLOB_BRACE | GLOB_NOMAGIC;
	memset(&g, 0, sizeof(g));
	g.gl_closedir = (void (*)(void *)) closedir; g.gl_readdir = (void *) readdir; g.gl_opendir = (void *) opendir; g.gl_lstat = lstat; g.gl_stat = stat;
	printf("flags %#x\n", f);
	for (int i = 0; i < 8; i++) { r = glob(a[i], f, NULL, &g); printf("%d ", r); }
	puts(""); show("append", 0, &g);
	const char *b[] = {"/t.gl/{a,b}", "/t.gl/{a,{b,c}}*", "{}", "/t.gl/{a", "/t.gl/zz{1,2}", "a,b}", "/t.gl/{,a}", "~", "~root", "~nosuch/x", "/t.gl/[ab]", "/t.gl/zz", "/t.gl/z*"};
	int fl[] = {GLOB_BRACE, GLOB_BRACE | GLOB_NOCHECK, GLOB_BRACE | GLOB_NOMAGIC, GLOB_NOMAGIC, GLOB_TILDE, GLOB_TILDE_CHECK, GLOB_ONLYDIR, 0};
	for (int j = 0; j < 8; j++) for (int i = 0; i < 13; i++) {
		char n[64]; memset(&g, 0, sizeof(g)); snprintf(n, sizeof(n), "%#x %s", fl[j], b[i]);
		r = glob(b[i], fl[j], NULL, &g); show(n, r, &g); if (!r) globfree(&g);
	}
	return 0;
}
