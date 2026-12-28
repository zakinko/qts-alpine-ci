/*
 * A call of a function that no library has, and a function with a resolver.
 * run.sh builds it for glibc.
 *
 *	undefined		does not make the call: status 0
 *	undefined call		makes it: status 127, as with glibc
 *	undefined now LIB	LIB lacks a function: RTLD_NOW must fail
 *	undefined lazy LIB	and RTLD_LAZY must load it
 */
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

extern void missing(void);

static int one(void) { return 1; }

static int (*resolve_picked(void))(void)
{
	__builtin_cpu_init();
	return one;
}

int picked(void) __attribute__((ifunc("resolve_picked")));

/* As data, the address needs a relocation of its own. */
static int (*const table[])(void) = { picked };

int
main(int argc, char **argv)
{
	int mode;

	if (picked() != 1 || table[0]() != 1) {
		puts("wrong function");
		return 1;
	}
	if (argc == 2 && strcmp(argv[1], "call") == 0)
		missing();
	if (argc == 3) {
		mode = strcmp(argv[1], "now") == 0 ? RTLD_NOW : RTLD_LAZY;
		if (dlopen(argv[2], mode) == NULL)
			return 2;
	}
	return 0;
}
