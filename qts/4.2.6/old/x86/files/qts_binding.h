/*
 * qts_binding.h: "Service Binding" of QTS, where the administrator chooses the
 * interfaces that a service may be reached on.
 *
 * The programs of QNAP listen on every address, and close a connection as soon
 * as they accept it if it came to an address that the service may not use.
 * /sbin/getbindaddr SERVICE prints those it may, one on a line: 0.0.0.0 alone
 * when there is no restriction, or else 127.0.0.1 and the ones that are allowed.
 */
#ifndef QTS_BINDING_H
#define QTS_BINDING_H

#include <sys/types.h>
#include <sys/socket.h>

#include <arpa/inet.h>
#include <netinet/in.h>

#include <stdio.h>
#include <string.h>

#define QTS_BINDING_MAX	64
#define QTS_BINDING_FN	static __attribute__((__unused__))

struct qts_binding {
	int any;
	int count;
	struct in6_addr addr[QTS_BINDING_MAX];	/* IPv4 is ::ffff:a.b.c.d */
};

static int
qts_binding_parse(char *line, struct in6_addr *addr)
{
	struct in_addr in;

	line[strcspn(line, "% \t\r\n")] = '\0';
	if (inet_pton(AF_INET6, line, addr) == 1)
		return 1;
	if (inet_pton(AF_INET, line, &in) != 1)
		return 0;
	memset(addr, 0, sizeof(*addr));
	memset(&addr->s6_addr[10], 0xff, 2);
	memcpy(&addr->s6_addr[12], &in, sizeof(in));
	return 1;
}

/* SERVICE is a word of the caller, never something from outside. */
static void
qts_binding_read(struct qts_binding *b, const char *service)
{
	char line[256];
	FILE *fp;

	memset(b, 0, sizeof(*b));
	(void)snprintf(line, sizeof(line),
	    "/sbin/getbindaddr %s 2>/dev/null", service);
	if ((fp = popen(line, "r")) == NULL)
		return;
	while (fgets(line, sizeof(line), fp) != NULL) {
		if (b->count == QTS_BINDING_MAX ||
		    !qts_binding_parse(line, &b->addr[b->count]))
			continue;
		if (strcmp(line, "0.0.0.0") == 0)
			b->any = 1;
		b->count++;
	}
	(void)pclose(fp);
}

/*
 * Whether a connection to the address LOCAL may stay.  If getbindaddr said
 * nothing, only those from the machine itself may.
 */
QTS_BINDING_FN int
qts_binding_allows(const struct qts_binding *b, const struct sockaddr *local)
{
	struct in6_addr addr;
	int i;

	if (b->any)
		return 1;
	if (local->sa_family == AF_INET6) {
		memcpy(&addr, &((const struct sockaddr_in6 *)local)->sin6_addr,
		    sizeof(addr));
	} else if (local->sa_family == AF_INET) {
		memset(&addr, 0, sizeof(addr));
		memset(&addr.s6_addr[10], 0xff, 2);
		memcpy(&addr.s6_addr[12],
		    &((const struct sockaddr_in *)local)->sin_addr, 4);
	} else {
		return 1;		/* a socket of this machine */
	}
	if (IN6_IS_ADDR_LOOPBACK(&addr) ||
	    (IN6_IS_ADDR_V4MAPPED(&addr) && addr.s6_addr[12] == 127))
		return 1;
	for (i = 0; i < b->count; i++)
		if (memcmp(&addr, &b->addr[i], sizeof(addr)) == 0)
			return 1;
	return 0;
}

/* The same for the connected socket FD, when it is asked only once. */
QTS_BINDING_FN int
qts_binding_allows_fd(const char *service, int fd)
{
	struct qts_binding b;
	struct sockaddr_storage local;
	socklen_t len = sizeof(local);

	memset(&local, 0, sizeof(local));
	if (getsockname(fd, (struct sockaddr *)&local, &len) != 0)
		return 0;
	qts_binding_read(&b, service);
	return qts_binding_allows(&b, (const struct sockaddr *)&local);
}

#endif /* QTS_BINDING_H */
