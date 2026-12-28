/* __strncat_chk: valid calls work, everything else must abort (signal 6) */
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
char *__strncat_chk(char *, const char *, size_t, size_t);
#define T(name, ...) { fflush(stdout); pid_t p = fork(); int st; if (!p) { static char r[4096]; char *volatile q = r; memset(r + 11, 'Z', 5); __VA_ARGS__; printf("%s: ok \"%.12s\" beyond %s\n", name, q, memcmp(r + 11, "ZZZZZ", 5) ? "OVERWRITTEN" : "kept"); fflush(stdout); _exit(0); } waitpid(p, &st, 0); if (WIFSIGNALED(st)) printf("%s: signal %d\n", name, WTERMSIG(st)); }
int main(void)
{
	static char l[64]; memset(l, 'y', 63);
	close(2);
	T("start of a long src", __strncat_chk(r, l, 3, 8))
	T("src without end next to dest", memcpy(r, "abc", 3); __strncat_chk(r + 3, r, 3, 8))
	T("overlap at the terminator", strcpy(r, "abc"); __strncat_chk(r + 3, r, 100, 8))
	T("overlap at the terminator, exact n", strcpy(r, "abc"); __strncat_chk(r + 3, r, 4, 8))
	T("same string", strcpy(r, "ab"); __strncat_chk(r, r, 5, 8))
	T("empty to itself", __strncat_chk(r, r, 5, 8))
	T("src before dest", strcpy(r, "abc"); __strncat_chk(r + 4, r, 100, 8))
	T("fills it", __strncat_chk(r, "1234567", 100, 8))
	T("one too many", __strncat_chk(r, "12345678", 100, 8))
	T("n SIZE_MAX", __strncat_chk(r, "12", (size_t)-1, 8))
	return 0;
}
