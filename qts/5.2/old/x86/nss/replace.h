/*
 * What wb_common.c and winbind_nss_linux.c of Samba need from lib/replace, to
 * build libnss_winbind.so.2 for the old glibc of QTS with the headers of musl.
 *
 * Only what is the same in both C libraries on 32-bit ARM and i386 may be used
 * here: struct passwd and group, sockets, poll, and the types of pthread.  The
 * one that is not, struct stat, never reaches glibc.
 */
#ifndef QTS_NSS_REPLACE_H
#define QTS_NSS_REPLACE_H

#include <sys/types.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/un.h>
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <poll.h>
#include <pthread.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define HAVE_DESTRUCTOR_ATTRIBUTE	1
#define HAVE_NSS_H			1
#define HAVE_PTHREAD			1
#define HAVE_PTHREAD_H			1
#define HAVE_UNIXSOCKET			1

#define ZERO_STRUCT(x)	memset(&(x), 0, sizeof(x))
#define SAFE_FREE(x)	do { free(x); (x) = NULL; } while (0)
#define _PUBLIC_	__attribute__((visibility("default")))

#define nss_wrapper_enabled()	false
#define uid_wrapper_enabled()	false
#define getprogname()		program_invocation_short_name

extern char *program_invocation_short_name;

/* The sizes in <bits/pthreadtypes.h> of glibc 2.5 for ARM EABI and i386 */
_Static_assert(sizeof(pthread_mutex_t) == 24, "pthread_mutex_t");
_Static_assert(sizeof(pthread_once_t) == 4, "pthread_once_t");
_Static_assert(sizeof(pthread_key_t) == 4, "pthread_key_t");

/*
 * pthread_atfork() of glibc is not in libpthread.so.0.  It is in the static
 * part, which calls this one of libc.so.6.
 */
extern void *__dso_handle;
int __register_atfork(void (*)(void), void (*)(void), void (*)(void), void *);

static inline int
qts_atfork(void (*prepare)(void), void (*parent)(void), void (*child)(void))
{
	return __register_atfork(prepare, parent, child, &__dso_handle);
}
#define pthread_atfork(a, b, c)	qts_atfork(a, b, c)

/* The start of struct stat64 in asm/stat.h, the same on ARM and i386 */
struct qts_kstat {
	uint64_t dev;
	uint32_t pad;
	uint32_t ino;
	uint32_t mode;
	uint32_t nlink;
	uint32_t uid;
	uint32_t gid;
	uint8_t rest[96];
};

static inline int
qts_lstat(const char *path, struct stat *st)
{
	struct qts_kstat k;

	memset(&k, 0, sizeof(k));
	if (syscall(SYS_lstat64, path, &k) == -1)
		return -1;
	memset(st, 0, sizeof(*st));
	st->st_mode = k.mode;
	st->st_uid = k.uid;
	return 0;
}
#define lstat(path, st)	qts_lstat(path, st)

#endif /* QTS_NSS_REPLACE_H */
