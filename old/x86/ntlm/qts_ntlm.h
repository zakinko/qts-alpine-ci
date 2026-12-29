#ifndef QTS_NTLM_H
#define QTS_NTLM_H

/*
 * The password of a user of a domain, for a server of musl that gets it in the
 * clear.  The server of QNAP asked ntlm_auth of Samba, through libuLinux_PDC,
 * and so does this.  The password goes over a socket: the command line of a
 * process is there for everyone to read.
 *
 * For a user in LDAP the server of QNAP got the hash through libnss_ldap.  Here
 * nslcd is asked, which logs on to the LDAP server as that user.  QTS uses
 * either a domain or LDAP, and nslcd runs only for LDAP.
 */
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>

#include <arpa/inet.h>

#include <ctype.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define QTS_NTLM_AUTH	"/usr/local/samba/bin/ntlm_auth"
#define QTS_NTLM_SEC	30
#define QTS_NTLM_MAX	256	/* of a name, and of a password */

/* the protocol of nslcd, as nslcd.h of nss-pam-ldapd describes it */
#define QTS_NSLCD		"/var/run/nslcd/socket"
#define QTS_NSLCD_VERSION	2
#define QTS_NSLCD_PAM_AUTHC	0x000d0001
#define QTS_NSLCD_BEGIN		1
#define QTS_NSLCD_PAM_SUCCESS	0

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

/* Read exactly len bytes, in the time that a login may take. */
static int
qts_ntlm_read(int s, void *buf, size_t len)
{
	struct pollfd pfd = { .fd = s, .events = POLLIN };
	struct timespec start, now;
	char *p = buf;
	ssize_t n;
	long left;

	(void)clock_gettime(CLOCK_MONOTONIC, &start);
	while (len > 0) {
		(void)clock_gettime(CLOCK_MONOTONIC, &now);
		left = QTS_NTLM_SEC - (long)(now.tv_sec - start.tv_sec);
		if (left <= 0)
			return 0;
		if (poll(&pfd, 1, (int)left * 1000) <= 0)
			continue;
		n = read(s, p, len);
		if (n <= 0)
			return 0;
		p += n;
		len -= (size_t)n;
	}
	return 1;
}

/* The first line of the answer is "OK", or it is no. */
static int
qts_ntlm_answer(int s)
{
	char line[3];

	return qts_ntlm_read(s, line, sizeof(line)) &&
	    memcmp(line, "OK\n", 3) == 0;
}

static char *
qts_nslcd_int(char *dst, uint32_t n)
{
	n = htonl(n);
	memcpy(dst, &n, sizeof(n));
	return dst + sizeof(n);
}

static char *
qts_nslcd_string(char *dst, const char *s)
{
	size_t len = strlen(s);

	dst = qts_nslcd_int(dst, (uint32_t)len);
	memcpy(dst, s, len);
	return dst + len;
}

static int
qts_nslcd_expect(int s, uint32_t want)
{
	uint32_t n;

	return qts_ntlm_read(s, &n, sizeof(n)) && ntohl(n) == want;
}

/*
 * The answer has the result of the login, the name that the server knows the
 * user by, and whether the account may be used.  Another name than the one
 * asked for is somebody else here.
 */
static int
qts_nslcd_answer(int s, const char *user)
{
	char name[QTS_NTLM_MAX];
	size_t len = strlen(user);

	return qts_nslcd_expect(s, QTS_NSLCD_VERSION) &&
	    qts_nslcd_expect(s, QTS_NSLCD_PAM_AUTHC) &&
	    qts_nslcd_expect(s, QTS_NSLCD_BEGIN) &&
	    qts_nslcd_expect(s, QTS_NSLCD_PAM_SUCCESS) &&
	    qts_nslcd_expect(s, (uint32_t)len) &&
	    qts_ntlm_read(s, name, len) && memcmp(name, user, len) == 0 &&
	    qts_nslcd_expect(s, QTS_NSLCD_PAM_SUCCESS);
}

/* The socket of nslcd, or -1 if it does not run */
static int
qts_nslcd_connect(void)
{
	struct sockaddr_un sun = { .sun_family = AF_UNIX, .sun_path = QTS_NSLCD };
	int s;

	s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
	if (s < 0)
		return -1;
	if (connect(s, (struct sockaddr *)&sun, sizeof(sun)) == 0)
		return s;
	(void)close(s);
	return -1;
}

static int
qts_nslcd_login(int s, const char *user, const char *password)
{
	char ask[2 * QTS_NTLM_MAX + 64], *p;
	int ok;

	p = qts_nslcd_int(ask, QTS_NSLCD_VERSION);
	p = qts_nslcd_int(p, QTS_NSLCD_PAM_AUTHC);
	p = qts_nslcd_string(p, user);
	p = qts_nslcd_string(p, "qts");	/* the service */
	p = qts_nslcd_string(p, "");	/* ruser */
	p = qts_nslcd_string(p, "");	/* rhost */
	p = qts_nslcd_string(p, "");	/* tty */
	p = qts_nslcd_string(p, password);
	ok = send(s, ask, (size_t)(p - ask), MSG_NOSIGNAL) == p - ask &&
	    qts_nslcd_answer(s, user);
	explicit_bzero(ask, sizeof(ask));
	return ok;
}

/* Does the domain take this password?  Whatever goes wrong means no. */
static int
qts_domain_login(const char *user, const char *password)
{
	char ask[2 * 3 * QTS_NTLM_MAX + 3], *p;
	int ok, pair[2], s;
	pid_t pid;

	/*
	 * Nobody is to be asked with no password at all.  For an LDAP server
	 * that is no login, and it says yes (RFC 4513, 5.1.2).
	 */
	if (*user == '\0' || *password == '\0' ||
	    strlen(user) > QTS_NTLM_MAX || strlen(password) > QTS_NTLM_MAX)
		return 0;
	s = qts_nslcd_connect();
	if (s >= 0) {
		ok = qts_nslcd_login(s, user, password);
		(void)close(s);
		return ok;
	}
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
