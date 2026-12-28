/* t34.c: the checked functions accept what C and the kernel accept, and stop
 * what overruns.  Run it on glibc and on gcompat, the output has to be equal. */
#define _GNU_SOURCE
#include <errno.h>
#include <netdb.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>
#include <wchar.h>

void *__memcpy_chk(void *, const void *, size_t, size_t);
void *__mempcpy_chk(void *, const void *, size_t, size_t);
void *__memmove_chk(void *, const void *, size_t, size_t);
void *__memset_chk(void *, int, size_t, size_t);
char *__strncpy_chk(char *, const char *, size_t, size_t);
char *__stpncpy_chk(char *, const char *, size_t, size_t);
char *__strcpy_chk(char *, const char *, size_t);
wchar_t *__wcscpy_chk(wchar_t *, const wchar_t *, size_t);
wchar_t *__wmemcpy_chk(wchar_t *, const wchar_t *, size_t, size_t);
ssize_t __recv_chk(int, void *, size_t, size_t, int);
ssize_t __recvfrom_chk(int, void *, size_t, size_t, int, struct sockaddr *, socklen_t *);
ssize_t __read_chk(int, void *, size_t, size_t);
int __getgroups_chk(int, gid_t *, size_t);
char *__realpath_chk(const char *, char *, size_t);
size_t __fread_chk(void *, size_t, size_t, size_t, FILE *);
char *__fgets_chk(char *, size_t, int, FILE *);

#define T(name, e) do { fflush(stdout); pid_t p = fork(); int st; \
	if (p == 0) { close(2); printf("%s: %ld\n", name, (long)(e)); fflush(stdout); _exit(0); } \
	waitpid(p, &st, 0); if (st) printf("%s: signal %d\n", name, WTERMSIG(st)); } while (0)

struct { char small[4]; char big[64]; wchar_t ws[4]; wchar_t wb[64]; } u = {"abc", "", L"abc", L""};
void *volatile nil;
volatile size_t zero;

static int look(const char *host, int flags)
{
	struct addrinfo h = {0}, *r = NULL;
	int k;

	h.ai_flags = flags; h.ai_family = AF_INET; h.ai_socktype = SOCK_STREAM;
	k = getaddrinfo(host, "80", &h, &r);
	if (k == 0) freeaddrinfo(r);
	return k;
}

int main(void)
{
	int sv[2], fd[2]; char b[8] = "1234567", rp[8192]; socklen_t l = 0;
	FILE *f = fmemopen("0123456789012345678901234567890", 31, "r");

	socketpair(AF_UNIX, SOCK_DGRAM, 0, sv); send(sv[0], "hello", 5, 0);
	pipe(fd);
	T("memcpy null 0", __memcpy_chk(nil, nil, zero, 0) == 0);
	T("memcpy self", __memcpy_chk(b, b, 8, 8) == b);
	T("mempcpy null 0", __mempcpy_chk(nil, nil, zero, 0) == 0);
	T("memmove null 0", __memmove_chk(b, nil, zero, 8) == b);
	T("memset null 0", __memset_chk(nil, 0, zero, 0) == 0);
	T("strncpy null 0", __strncpy_chk(b, nil, zero, 8) == b);
	T("strncpy near", (__strncpy_chk(u.big, u.small, 64, 64), strlen(u.big) + u.big[63]));
	T("stpncpy near", __stpncpy_chk(u.big, u.small, 64, 64) - u.big);
	T("strcpy near", strlen(__strcpy_chk(u.big, u.small, 64)));
	T("wcscpy near", wcslen(__wcscpy_chk(u.wb, u.ws, 64)));
	T("wmemcpy null 0", __wmemcpy_chk(u.wb, nil, zero, 64) == u.wb);
	T("memcpy over", __memcpy_chk(u.big, u.wb, 65, 64) != 0);
	T("strncpy over", __strncpy_chk(u.big, "x", 65, 64) != 0);
	T("strcpy over", __strcpy_chk(b, "123456789", 8) != 0);
	T("wcscpy over", __wcscpy_chk(u.ws, L"abcdef", 4) != 0);
	T("recv length", __recv_chk(sv[1], nil, 0, -1, MSG_PEEK | MSG_TRUNC));
	T("recvfrom len", __recvfrom_chk(sv[1], b, 8, 8, MSG_PEEK, nil, &l));
	T("recv over", __recv_chk(sv[1], b, 9, 8, MSG_PEEK));
	T("read null 0", __read_chk(fd[0], nil, 0, -1));
	T("getgroups count", __getgroups_chk(0, nil, -1) >= 0);
	T("realpath null", (long)__realpath_chk(nil, rp, sizeof rp) + errno);
	T("fread size 0", __fread_chk(b, 8, zero, 3, f));
	T("fread over", __fread_chk(b, 8, 3, 3, f));
	T("fgets 0", (long)__fgets_chk(b, 8, 0, f));
	T("fgets over", __fgets_chk(b, 8, 9, f) != 0);
	T("AI_IDN", look("127.0.0.1", AI_IDN));
	T("AI_CANONIDN", look("127.0.0.1", AI_IDN | AI_CANONNAME | AI_CANONIDN));
	T("bad flag", look("127.0.0.1", 0x4000) == EAI_BADFLAGS);
	return 0;
}
