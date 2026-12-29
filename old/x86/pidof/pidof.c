/*
 * pidof [-s] name ...
 *
 * As the one of QTS: a process matches by the name that the kernel has for it, and the oldest one is
 * first. busybox of today also compares the file that a process runs, so that "pidof apache" finds
 * apache-dav and apache_proxys, which are links to apache, and scripts of QTS would kill them all. It
 * also prints the newest one first.
 */
#include <ctype.h>
#include <dirent.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define COMM_LEN	15		/* TASK_COMM_LEN of the kernel, without the NUL */

static int
name_of(const char *pid, char *buf, int size)
{
	char path[64];
	FILE *fp;
	int ok;

	(void)snprintf(path, sizeof(path), "/proc/%.20s/comm", pid);
	if ((fp = fopen(path, "r")) == NULL)
		return 0;
	ok = fgets(buf, size, fp) != NULL;
	(void)fclose(fp);
	if (ok)
		buf[strcspn(buf, "\n")] = '\0';
	return ok;
}

/* Print the processes with the name, and return how many there were. */
static int
print_pids(DIR *proc, const char *name, int single, int found)
{
	char comm[COMM_LEN + 2];
	struct dirent *d;

	rewinddir(proc);
	while ((d = readdir(proc)) != NULL) {
		if (!isdigit((unsigned char)d->d_name[0]) ||
		    !name_of(d->d_name, comm, (int)sizeof(comm)) ||
		    strncmp(comm, name, COMM_LEN) != 0)
			continue;
		(void)printf("%s%s", found++ > 0 ? " " : "", d->d_name);
		if (single)
			break;
	}
	return found;
}

int
main(int argc, char **argv)
{
	DIR *proc;
	int ch, found = 0, single = 0;

	while ((ch = getopt(argc, argv, "s")) != -1) {
		if (ch != 's') {
			(void)fprintf(stderr, "usage: pidof [-s] name ...\n");
			return 1;
		}
		single = 1;
	}
	if ((proc = opendir("/proc")) == NULL) {
		perror("/proc");
		return 1;
	}
	for (argv += optind; *argv != NULL; argv++)
		found = print_pids(proc, *argv, single, found);
	(void)closedir(proc);
	(void)putchar('\n');
	return found > 0 ? 0 : 1;
}
