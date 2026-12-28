/* signal sets: numbers that are not a signal, and that nothing else changed */
#include <errno.h>
#include <signal.h>
#include <stdio.h>

int
main(void)
{
	static const int none[] = { -2147483647 - 1, -64, -1, 0, 65, 66, 128, 1024, 2147483647 };
	sigset_t set, full;
	int i, j, ret;

	sigemptyset(&set);
	sigfillset(&full);
	for (i = 0; i < (int)(sizeof(none) / sizeof(none[0])); i++) {
		errno = 0; ret = sigismember(&set, none[i]);
		printf("%d: is %d %d", none[i], ret, errno == EINVAL);
		errno = 0; ret = sigaddset(&set, none[i]);
		printf(" add %d %d", ret, errno == EINVAL);
		errno = 0; ret = sigdelset(&set, none[i]);
		printf(" del %d %d\n", ret, errno == EINVAL);
	}
	for (i = 1; i <= 64; i++) {
		errno = 0;
		printf("%d: empty %d", i, sigismember(&set, i));
		if (i < 32 || i > 34)	/* 32 to 34 belong to the libc */
			printf(" full %d", sigismember(&full, i));
		ret = sigaddset(&set, i);
		for (j = 1; ret == 0 && j <= 64; j++)
			if (sigismember(&set, j) != (i == j))
				printf(" wrong %d", j);
		sigemptyset(&set);
		printf(" %d\n", errno);
	}
	for (i = 1; sigismember(&set, i) != -1; i++)
		if (i > 100000) {
			puts("counting never ends");
			break;
		}
	printf("%d signals\n", i - 1);
	return 0;
}
