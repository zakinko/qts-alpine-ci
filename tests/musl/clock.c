#include <errno.h>
#include <pthread.h>
#include <stdio.h>
#include <time.h>

/* Wait with a clock of choice: until the time is over, and until woken. */

#define NSEC	1000000000L

static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t cond = PTHREAD_COND_INITIALIZER;
static pthread_rwlock_t rwlock = PTHREAD_RWLOCK_INITIALIZER;
static int ready, failed;

static struct timespec
after(clockid_t clock, long ms)
{
	struct timespec t;

	clock_gettime(clock, &t);
	t.tv_sec += ms / 1000;
	t.tv_nsec += ms % 1000 * 1000000;
	if (t.tv_nsec >= NSEC) {
		t.tv_nsec -= NSEC;
		t.tv_sec++;
	}
	return t;
}

static long
elapsed(const struct timespec *start)
{
	struct timespec t;

	clock_gettime(CLOCK_MONOTONIC, &t);
	return (t.tv_sec - start->tv_sec) * 1000 +
	    (t.tv_nsec - start->tv_nsec) / 1000000;
}

static void
check(const char *what, int got, int want, long ms, long min, long max)
{
	if (got == want && ms >= min && ms < max)
		return;
	printf("%s: %d, not %d, after %ld ms\n", what, got, want, ms);
	failed = 1;
}

/* Hold the locks, so that the caller has to wait for them. */
static void *
timeouts(void *arg)
{
	clockid_t clock = *(clockid_t *)arg;
	struct timespec start = after(CLOCK_MONOTONIC, 0), t;
	int error;

	t = after(clock, 100);
	error = pthread_mutex_clocklock(&mutex, clock, &t);
	check("mutex", error, ETIMEDOUT, elapsed(&start), 99, 2000);

	start = after(CLOCK_MONOTONIC, 0);
	t = after(clock, 100);
	error = pthread_rwlock_clockrdlock(&rwlock, clock, &t);
	check("rdlock", error, ETIMEDOUT, elapsed(&start), 99, 2000);

	start = after(CLOCK_MONOTONIC, 0);
	t = after(clock, 100);
	error = pthread_rwlock_clockwrlock(&rwlock, clock, &t);
	check("wrlock", error, ETIMEDOUT, elapsed(&start), 99, 2000);
	return NULL;
}

static void *
wake(void *arg)
{
	struct timespec t = { 0, 100000000 };

	(void)arg;
	nanosleep(&t, NULL);
	pthread_mutex_lock(&mutex);
	ready = 1;
	pthread_cond_signal(&cond);
	pthread_mutex_unlock(&mutex);
	return NULL;
}

static void
test(clockid_t clock)
{
	struct timespec start, t;
	pthread_t thread;
	int error;

	pthread_mutex_lock(&mutex);
	pthread_rwlock_wrlock(&rwlock);
	pthread_create(&thread, NULL, timeouts, &clock);
	pthread_join(thread, NULL);
	pthread_rwlock_unlock(&rwlock);

	start = after(CLOCK_MONOTONIC, 0);
	t = after(clock, 100);
	while ((error = pthread_cond_clockwait(&cond, &mutex, clock, &t)) == 0)
		continue;
	check("cond", error, ETIMEDOUT, elapsed(&start), 99, 2000);

	ready = 0;
	start = after(CLOCK_MONOTONIC, 0);
	t = after(clock, 10000);
	pthread_create(&thread, NULL, wake, NULL);
	for (error = 0; !ready && error == 0; )
		error = pthread_cond_clockwait(&cond, &mutex, clock, &t);
	check("woken", error, 0, elapsed(&start), 50, 5000);
	pthread_mutex_unlock(&mutex);
	pthread_join(thread, NULL);

	/* All of them are free now. */
	check("free mutex", pthread_mutex_clocklock(&mutex, clock, &t), 0, 0, 0, 1);
	pthread_mutex_unlock(&mutex);
	check("free rdlock", pthread_rwlock_clockrdlock(&rwlock, clock, &t), 0, 0, 0, 1);
	pthread_rwlock_unlock(&rwlock);
	check("free wrlock", pthread_rwlock_clockwrlock(&rwlock, clock, &t), 0, 0, 0, 1);
	pthread_rwlock_unlock(&rwlock);
}

int
main(void)
{
	struct timespec t = after(CLOCK_REALTIME, 10);
	clockid_t bad = CLOCK_PROCESS_CPUTIME_ID;

	test(CLOCK_REALTIME);
	test(CLOCK_MONOTONIC);

	pthread_mutex_lock(&mutex);
	check("bad clock", pthread_cond_clockwait(&cond, &mutex, bad, &t), EINVAL, 0, 0, 1);
	pthread_mutex_unlock(&mutex);
	check("bad clock", pthread_mutex_clocklock(&mutex, bad, &t), EINVAL, 0, 0, 1);
	check("bad clock", pthread_rwlock_clockrdlock(&rwlock, bad, &t), EINVAL, 0, 0, 1);
	check("bad clock", pthread_rwlock_clockwrlock(&rwlock, bad, &t), EINVAL, 0, 0, 1);
	return failed;
}
