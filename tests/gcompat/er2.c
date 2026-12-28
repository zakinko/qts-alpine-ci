/*
 * The variables of error(3): run it with glibc and with gcompat and compare
 * the output.  The status of the last call is 3.
 */
#include <errno.h>
#include <error.h>
#include <stdio.h>
#include <string.h>

static void
name(void)
{
	fputs("name> ", stderr);
}

int
main(void)
{
	char file[] = "a.c";

	setvbuf(stderr, NULL, _IONBF, 0);
	error(0, 0, "plain %d", 1);
	error(0, ENOENT, "with errno");
	error_at_line(0, 0, file, 5, "line");
	error_at_line(0, 0, file, 5, "line again");
	error_one_per_line = 1;
	error_at_line(0, 0, file, 6, "one");
	error_at_line(0, 0, file, 6, "not printed");
	error_at_line(0, 0, "b.c", 6, "another file");
	error_at_line(0, 0, "b.c", 7, "another line");
	error_print_progname = name;
	error(0, 0, "own name");
	error_at_line(0, 0, "b.c", 8, "own name");
	printf("count %u\n", error_message_count);
	error_at_line(3, 0, "c.c", 9, "exit");
	return 0;
}
