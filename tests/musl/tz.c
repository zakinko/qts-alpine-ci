/* tz.c ZONE...: what the zone files of QTS (TZif of version 1) give.
 * Run it on glibc and on musl, the output has to be equal. */
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

int main(int argc, char **argv)
{
	char b[80];
	struct tm *t;
	time_t c, k;
	int i;

	for (i = 1; i < argc; i++) {
		setenv("TZ", argv[i], 1); tzset();
		for (c = -1000000000; c < 2100000000; c += 5011200 + 3601) {
			t = localtime(&c);
			strftime(b, sizeof b, "%F %T %Z %z", t);
			t->tm_isdst = -1; k = mktime(t);
			printf("%s %s %d %ld\n", argv[i], b, t->tm_isdst, (long)(k - c));
		}
		c = 1798500000; localtime(&c);
		printf("%s timezone %ld\n", argv[i], timezone);
	}
	return 0;
}
