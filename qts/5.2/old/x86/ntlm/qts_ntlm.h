#ifndef QTS_NTLM_H
#define QTS_NTLM_H

/*
 * The password of a user of a domain, for a server of musl that gets it in the
 * clear.  The server of QNAP asked ntlm_auth of Samba, through libuLinux_PDC,
 * and so does this.  The password goes over a socket: the command line of a
 * process is there for everyone to read.
 */
#include <sys/socket.h>
#include <sys/wait.h>

#include <ctype.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define QTS_NTLM_AUTH	"/usr/local/samba/bin/ntlm_auth"
#define QTS_NTLM_SEC	30
#define QTS_NTLM_MAX	256	/* of a name, and of a password */

/* Is the user one of the NAS itself?  If that cannot be told, then yes. */
static int
qts_is_local_user(const char *name)
{
	char *line = NULL;
	size_t len = strlen(name), size = 0;
	int found = 0;
	FILE *fp;

	fp = fopen("/etc/passwd", "re");
	if (fp == NULL)
		return 1;
	while (!found && getline(&line, &size, fp) > 0)
		found = strncmp(line, name, len) == 0 && line[len] == ':';
	free(line);
	(void)fclose(fp);
	return found;
}

/* Append s to dst as "%XX", the way ntlm_auth takes it (RFC 1738, 2.2). */
static char *
qts_ntlm_quote(char *dst, const char *s)
{
	static const char hex[] = "0123456789ABCDEF";

	for (; *s != '\0'; s++) {
		unsigned char c = (unsigned char)*s;

		if (isalnum(c)) {
			*dst++ = (char)c;
			continue;
		}
		*dst++ = '%';
		*dst++ = hex[c >> 4];
		*dst++ = hex[c & 15];
	}
	return dst;
}

static void
qts_ntlm_child(int s)
{
	int fd;

	fd = open("/dev/null", O_WRONLY);
	if (fd < 0 || dup2(s, 0) < 0 || dup2(s, 1) < 0 || dup2(fd, 2) < 0)
		_exit(126);
	for (fd = 3; fd < 1024; fd++)
		(void)close(fd);
	(void)execl(QTS_NTLM_AUTH, "ntlm_auth",
	    "--helper-protocol=squid-2.5-basic", (char *)NULL);
	_exit(127);
}

/* The first line of the answer is "OK", or it is no. */
static int
qts_ntlm_answer(int s)
{
	struct pollfd pfd = { .fd = s, .events = POLLIN };
	struct timespec start, now;
	char line[8];
	size_t len = 0;
	long left;

	(void)clock_gettime(CLOCK_MONOTONIC, &start);
	while (len < 3) {
		(void)clock_gettime(CLOCK_MONOTONIC, &now);
		left = QTS_NTLM_SEC - (long)(now.tv_sec - start.tv_sec);
		if (left <= 0)
			return 0;
		if (poll(&pfd, 1, (int)left * 1000) <= 0)
			continue;
		if (read(s, line + len, 1) != 1)
			return 0;
		len++;
	}
	return memcmp(line, "OK\n", 3) == 0;
}

/* Does the domain take this password?  Whatever goes wrong means no. */
static int
qts_domain_login(const char *user, const char *password)
{
	char ask[2 * 3 * QTS_NTLM_MAX + 3], *p;
	int ok, pair[2];
	pid_t pid;

	/* winbindd is not to be asked with no password at all */
	if (*user == '\0' || *password == '\0' ||
	    strlen(user) > QTS_NTLM_MAX || strlen(password) > QTS_NTLM_MAX)
		return 0;
	if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, pair) < 0)
		return 0;
	pid = fork();
	if (pid == 0)
		qts_ntlm_child(pair[1]);
	(void)close(pair[1]);
	if (pid < 0) {
		(void)close(pair[0]);
		return 0;
	}

	p = qts_ntlm_quote(ask, user);
	*p++ = ' ';
	p = qts_ntlm_quote(p, password);
	*p++ = '\n';
	ok = send(pair[0], ask, (size_t)(p - ask), MSG_NOSIGNAL) == p - ask &&
	    qts_ntlm_answer(pair[0]);
	explicit_bzero(ask, sizeof(ask));
	(void)close(pair[0]);
	/* a server that ignores SIGCHLD has nothing to wait for */
	(void)kill(pid, SIGKILL);
	(void)waitpid(pid, NULL, 0);
	return ok;
}

#endif
