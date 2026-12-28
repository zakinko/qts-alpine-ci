#include <sys/stat.h>
#include <sys/wait.h>

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/*
 * Start a script that has no "#!".  Only the functions that look for a file in
 * PATH use the shell for it.  The output has to be the same as on glibc.
 */

static char *args[] = { "zero", "one", "two words", NULL };
static char *none[] = { NULL };
static char *env[] = { "WHO=env", "PATH=/nowhere", NULL };

static void
make(const char *name, const char *text, mode_t mode)
{
	int fd = open(name, O_CREAT | O_TRUNC | O_WRONLY, mode);

	if (fd == -1 || write(fd, text, strlen(text)) == -1)
		exit(1);
	fchmod(fd, mode);
	close(fd);
}

static void
try(int n)
{
	char longname[600];
	int status;

	memset(longname, 'x', sizeof(longname));
	longname[sizeof(longname) - 1] = '\0';
	printf("%d: ", n);
	fflush(stdout);
	if (fork() == 0) {
		switch (n) {
		case 0:	execvp("./script", args); break;
		case 1:	execvpe("./script", args, env); break;
		case 2:	execlp("./script", "zero", "one", "two words", (char *)NULL); break;
		case 3:	execvp("script", args); break;
		case 4:	execvpe("script", args, env); break;
		case 5:	execlp("script", "zero", (char *)NULL); break;
		case 6:	execvp("./script", none); break;
		case 7:	execv("./script", args); break;
		case 8:	execl("./script", "zero", (char *)NULL); break;
		case 9:	execvp("denied", args); break;
		case 10: execvp("missing", args); break;
		case 11: execvp("", args); break;
		case 12: execvp(longname, args); break;
		case 13: execlp("echo", "echo", "a program", (char *)NULL); break;
		case 14: execvp("hashbang", args); break;
		case 15: unsetenv("PATH"); execlp("echo", "echo", "no PATH", (char *)NULL); break;
		case 16: setenv("PATH", "", 1); execvp("script", args); break;
		}
		printf("errno %d\n", errno);
		fflush(stdout);
		_exit(9);
	}
	wait(&status);
	printf("status %d\n", WEXITSTATUS(status));
}

int
main(void)
{
	char dir[] = "/root/execscript.XXXXXX";
	char *path;
	int n;

	if (mkdtemp(dir) == NULL || chdir(dir) == -1)
		return 1;
	mkdir("empty", 0755);
	make("file", "", 0644);
	make("script", "echo \"$0|$1|$2|$#|$WHO\"\nexit 3\n", 0755);
	make("denied", "echo no\n", 0644);
	make("hashbang", "#!/bin/sh\necho \"$1|$#\"\nexit 4\n", 0755);
	if (asprintf(&path, "/nowhere:file:empty::%s:/bin:/usr/bin", ".") == -1)
		return 1;
	setenv("PATH", path, 1);
	setenv("WHO", "environ", 1);
	for (n = 0; n <= 16; n++)
		try(n);
	free(path);
	unlink("file");
	unlink("script");
	unlink("denied");
	unlink("hashbang");
	rmdir("empty");
	return rmdir(dir) == -1;
}
