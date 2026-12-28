/* %n: only one in writable memory must end the program (signal 6) */
#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <syslog.h>
#include <unistd.h>
#include <wchar.h>
int __snprintf_chk(char *, size_t, int, size_t, const char *, ...);
int __sprintf_chk(char *, int, size_t, const char *, ...);
int __printf_chk(int, const char *, ...);
int __swprintf_chk(wchar_t *, size_t, int, size_t, const wchar_t *, ...);
#define T(name, ...) { fflush(stdout); pid_t p = fork(); int st; if (!p) { char b[99] = ""; wchar_t w[99]; int n = -1; errno = 5; __VA_ARGS__; printf("%s: n=%d errno=%d %s\n", name, n, errno, b); fflush(stdout); _exit(0); } waitpid(p, &st, 0); if (WIFSIGNALED(st)) printf("%s: signal %d\n", name, WTERMSIG(st)); }
#define W(x) strdup(x)
int main(void)
{
	close(2);
	T("read-only", __snprintf_chk(b, 99, 1, 99, "abc%n", &n))
	T("heap", __snprintf_chk(b, 99, 1, 99, W("abc%n"), &n))
	T("heap flag 0", __snprintf_chk(b, 99, 0, 99, W("abc%n"), &n))
	T("heap 1$", __snprintf_chk(b, 99, 1, 99, W("%1$n"), &n))
	T("heap hhn", __snprintf_chk(b, 99, 1, 99, W("ab%hhn"), &n))
	T("heap *", __snprintf_chk(b, 99, 1, 99, W("%d%*dx%lln"), 1, 2, 3, &(long long){0}))
	T("heap %%n", __snprintf_chk(b, 99, 1, 99, W("%%n %d %s"), 7, "%n"))
	T("heap %sn", __snprintf_chk(b, 99, 1, 99, W("%sn%5.2fn"), "q", 1.5))
	T("sprintf", __sprintf_chk(b, 1, 99, W("abc%n"), &n))
	T("printf", __printf_chk(1, W("abc%n"), &n))
	T("wide read-only", __swprintf_chk(w, 99, 1, 99, L"abc%n", &n))
	T("wide heap", __swprintf_chk(w, 99, 1, 99, wcsdup(L"abc%n"), &n))
	T("wide heap no n", n = __swprintf_chk(w, 99, 1, 99, wcsdup(L"%dn"), 5))
	T("stack", char f[9]; strcpy(f, "%n"); __snprintf_chk(b, 99, 1, 99, f, &n))
	return 0;
}
