/*
 * The recycle bin of QTS is libtrash.so, preloaded into smbd.  It moves a file
 * to @Recycle in its own unlink(2).  Samba deletes with unlinkat(2), which
 * libtrash does not know, so the file would be gone.  The smbd of QNAP calls
 * unlink(2) as root for files in a data volume; do the same here.
 *
 * To be loaded after libtrash.so.  unlink() below is the one of libtrash; the
 * next one it calls is unlink(2) of the libc, so nothing comes back to us.
 *
 * cc -O2 -Wall -Wextra -fPIC -shared -Wl,-z,relro,-z,now -o trashat.so trashat.c
 */
#define _GNU_SOURCE
#include <sys/stat.h>
#include <sys/syscall.h>

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int
real_unlinkat(int fd, const char *name, int flags)
{
	return (int)syscall(SYS_unlinkat, fd, name, flags);
}

/* seteuid(3) would change all threads. */
static int
thread_seteuid(uid_t uid)
{
	return (int)syscall(SYS_setresuid, (uid_t)-1, uid, (uid_t)-1);
}

/* The path of name in the directory fd, without symbolic links before name. */
static int
full_path(int fd, const char *name, char *path, size_t size)
{
	char link[32];
	ssize_t len;

	(void)snprintf(link, sizeof(link), "/proc/self/fd/%d", fd);
	len = readlink(link, path, size);
	if (len <= 0 || path[0] != '/' ||
	    (size_t)len + 1 + strlen(name) >= size)
		return -1;
	path[len] = '/';
	(void)strcpy(path + len + 1, name);
	return 0;
}

/*
 * The directory can have been removed or renamed since it was opened, or be
 * outside of a chroot.  Then the path is of something else or of nothing.
 */
static int
same_file(int fd, const char *name, const char *path)
{
	struct stat a, b;

	return fstatat(fd, name, &a, AT_SYMLINK_NOFOLLOW) == 0 &&
	    lstat(path, &b) == 0 && a.st_dev == b.st_dev && a.st_ino == b.st_ino;
}

/* Could the user do it without us?  The unlink will be done as root. */
static int
may_delete(int fd, const char *name)
{
	struct stat dir, file;
	uid_t uid = geteuid();

	if (faccessat(fd, ".", W_OK | X_OK, AT_EACCESS) != 0 ||
	    fstatat(fd, ".", &dir, 0) != 0 ||
	    fstatat(fd, name, &file, AT_SYMLINK_NOFOLLOW) != 0)
		return 0;
	return (dir.st_mode & S_ISVTX) == 0 || uid == 0 ||
	    uid == dir.st_uid || uid == file.st_uid;
}

/* The files for which smbd of QNAP calls unlink(2). */
static int
wants_trash(const char *path)
{
	char target[PATH_MAX], cwd[PATH_MAX];
	size_t len;

	if (realpath(path, target) == NULL ||
	    strncmp(target, "/share/external", 15) == 0 ||
	    strstr(target, "_DATA/") == NULL)
		return 0;

	/* What the Mac leaves at the top of the share, the cwd of smbd. */
	if (getcwd(cwd, sizeof(cwd)) == NULL)
		return 0;
	len = strlen(cwd);
	if (strncmp(path, cwd, len) == 0 && path[len] == '/' &&
	    (strncmp(path + len + 1, ".AppleDouble", 12) == 0 ||
	    strncmp(path + len + 1, ".DS_Store", 9) == 0))
		return 0;
	return 1;
}

/* Open the directory that path is in, and point name to what follows. */
static int
open_parent(int fd, const char *path, const char **name)
{
	char dir[PATH_MAX];
	const char *slash = strrchr(path, '/');

	*name = slash == NULL ? path : slash + 1;
	if (**name == '\0' || (size_t)(*name - path) >= sizeof(dir))
		return -1;
	(void)memcpy(dir, path, (size_t)(*name - path));
	dir[*name - path] = '\0';
	return openat(fd, slash == NULL ? "." : dir,
	    O_PATH | O_DIRECTORY | O_CLOEXEC);
}

/* unlink(2) of libtrash as root, in this thread only */
static int
trash(const char *path)
{
	uid_t uid = geteuid();
	int error, ret;

	if (uid != 0 && thread_seteuid(0) != 0)
		return -1;
	ret = unlink(path);
	error = errno;
	if (uid != 0 && thread_seteuid(uid) != 0)
		abort();
	errno = error;
	return ret;
}

int
unlinkat(int fd, const char *file, int flags)
{
	char path[PATH_MAX];
	const char *name;
	int dir, use_trash;

	if (flags != 0 || file == NULL ||
	    (dir = open_parent(fd, file, &name)) == -1)
		return real_unlinkat(fd, file, flags);

	use_trash = full_path(dir, name, path, sizeof(path)) == 0 &&
	    wants_trash(path) && may_delete(dir, name) &&
	    same_file(dir, name, path);
	(void)close(dir);
	return use_trash ? trash(path) : real_unlinkat(fd, file, flags);
}
