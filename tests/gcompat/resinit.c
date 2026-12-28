/*
 * res_init and res_ninit must return: gcompat called itself for ever.
 * Build it on glibc, run it on both: chroot TREE /root/resinit
 */
#include <resolv.h>
#include <stdio.h>
#include <unistd.h>

int
main(void)
{
	static struct __res_state st;
	int a, b;

	alarm(5);
	a = res_init();
	b = res_ninit(&st);
	res_nclose(&st);
	printf("res_init %d res_ninit %d\n", a, b);
	return a != 0 || b != 0;
}
