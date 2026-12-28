#include <stdio.h>
#include <string.h>
#include <time.h>

/* A %Z must work before anything has loaded the zone. */
int
main(void)
{
	struct tm tm;
	char *p;

	memset(&tm, 0, sizeof(tm));
	p = strptime("Dec 27 05:20:00 2026 GMT", "%b %d %H:%M:%S %Y %Z", &tm);
	if (p == NULL || *p != '\0')
		return 1;
	printf("%d %d %d\n", tm.tm_year, tm.tm_mon, tm.tm_mday);
	return 0;
}
