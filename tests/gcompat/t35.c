/* t35.c: a pthread_t whose lifetime is over gives an error.  qShield of QTS
 * joins its manager thread twice when it stops.  Run it on glibc and on musl,
 * the output has to be equal.  It starts with a stress of right uses, which
 * must not hang; with an argument it does only that: 1 adds a signal every ms,
 * 2 adds seteuid(), which stops every thread. */
#define _GNU_SOURCE
#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static void *ret(void *a) { return a; }
static void *nap(void *a) { for (;;) sleep(100); return a; }
static void *spin(void *a)
{
	volatile long n = 0;

	pthread_setcanceltype(PTHREAD_CANCEL_ASYNCHRONOUS, 0);
	for (;;) n++;
	return a;
}
static volatile int stop;
static void *churn(void *a)
{
	pthread_t t;
	void *r;
	long bad = 0;

	for (int i = 0; i < 600; i++) {
		if (pthread_create(&t, 0, i % 3 ? ret : nap, &t)) { bad++; continue; }
		if (i % 3 == 0) bad += pthread_cancel(t) != 0;
		if (i % 5 == 0) bad += pthread_kill(t, 0) != 0;
		if (i % 7 == 0 && i % 3) { bad += pthread_detach(t) != 0; continue; }
		bad += pthread_join(t, &r) != 0 || r != (i % 3 ? (void *)&t : PTHREAD_CANCELED);
	}
	return (void *)bad;
}
static void *caller(void *a)	/* seteuid() needs an answer of every thread */
{
	long bad = 0;

	while (!stop) { bad += seteuid(geteuid()) != 0; usleep(300); }
	return (void *)bad;
}
static void hup(int s) { pthread_kill(pthread_self(), 0); }
static int stress(int mode)
{
	pthread_t c[8], s;
	void *r;
	long bad = 0;
	int i;

	if (mode & 1) { signal(SIGALRM, hup); ualarm(1000, 1000); }
	stop = !(mode & 2);
	pthread_create(&s, 0, caller, 0);
	for (i = 0; i < 8; i++) pthread_create(&c[i], 0, churn, 0);
	for (i = 0; i < 8; i++) { pthread_join(c[i], &r); bad += (long)r; }
	stop = 1; pthread_join(s, &r); ualarm(0, 0);
	printf("churn %ld\n", bad + (long)r);

	return bad != 0;
}
static pthread_t mainth;
static void *joinmain(void *a)
{
	void *r;
	int k = pthread_join(mainth, &r);

	printf("main joined %d %s,", k, (char *)r); printf(" again %d\n", pthread_join(mainth, 0));
	fflush(stdout);
	_exit(0);
}

int main(int argc, char **argv)
{
	int mode = argc > 1 ? atoi(argv[1]) : 0;
	pthread_t t, s;
	void *r;
	int st;

	setvbuf(stdout, 0, _IONBF, 0);
	if (mode) return stress(mode & 3);
	stress(3);
	pthread_create(&t, 0, nap, 0);
	printf("cancel %d", pthread_cancel(t)); printf(" join %d", pthread_join(t, &r));
	printf(" %d again %d\n", r == PTHREAD_CANCELED, pthread_join(t, 0));
	printf("detach %d\n", pthread_detach(t));
	pthread_create(&t, 0, ret, "x"); usleep(100000);
	printf("ended: kill %d cancel %d", pthread_kill(t, 0), pthread_cancel(t));
	printf(" join %d", pthread_join(t, &r)); printf(" %s\n", (char *)r);
	pthread_create(&t, 0, nap, 0);
	printf("tryjoin %d", pthread_tryjoin_np(t, 0)); printf(" detach %d", pthread_detach(t));
	printf(" join %d", pthread_join(t, 0)); printf(" detach %d\n", pthread_detach(t));
	printf("self %d\n", pthread_join(pthread_self(), 0));
	pthread_create(&t, 0, spin, 0); usleep(50000);
	printf("async %d", pthread_cancel(t)); printf(" %d\n", pthread_join(t, 0));

	pthread_create(&t, 0, ret, "y"); usleep(50000);
	if (fork() == 0) { printf("child join %d\n", pthread_create(&s, 0, ret, 0) || pthread_join(s, 0)); _exit(0); }
	wait(&st); printf("child %d join %d\n", st, pthread_join(t, 0));
	mainth = pthread_self(); pthread_create(&t, 0, joinmain, 0);
	pthread_exit("m");
}
