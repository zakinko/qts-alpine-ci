/* assign stdout, as the glibc manual allows; the parent sees where the text went */
#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
int main(void)
{
	char b[200] = "", c[200] = ""; FILE *old = stdout, *f = fmemopen(b, sizeof(b), "w"), *in = fmemopen("42 x\n", 5, "r"); int n = 0;
	stdout = f; printf("%d,", 1); puts("two"); putchar('3'); vfprintf(stdout, "four", (__builtin_va_list){0}); fflush(NULL); stdout = old;
	stdin = in; scanf("%d", &n); int ch = getchar();
	FILE *e = stderr; stderr = fmemopen(c, sizeof(c), "w"); perror("p"); fclose(stderr); stderr = e;
	printf("new [%s] scanf %d getchar %d perror [%s] pid name %s", b, n, ch, c, program_invocation_short_name); puts("");
	return 0;
}
