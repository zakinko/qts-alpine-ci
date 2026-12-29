/*
 * ldap_pass: print the password that the NAS logs on to its LDAP server with.
 * QTS keeps it in /etc/config/nss_ldap.ensecret, and only its own library reads
 * that file.  A program of glibc, for root.
 */
#define QTS_PASS_MAX	256	/* get_ldap_root_pass() reads no more */

extern int get_ldap_root_pass(char *);
extern int puts(const char *);
extern int __libc_start_main(int (*)(int, char **), int, char **,
    void (*)(void), void (*)(void), void (*)(void), void *);

static int
ldap_pass(int argc __attribute__((unused)), char **argv __attribute__((unused)))
{
	char pass[QTS_PASS_MAX];

	if (get_ldap_root_pass(pass) != 0)
		return 1;
	return puts(pass) < 0;
}

/* The start files of the compiler belong to musl. */
__attribute__((used)) static void
start(long *sp)
{
	(void)__libc_start_main(ldap_pass, (int)*sp, (char **)(sp + 1),
	    0, 0, 0, sp);
	__builtin_trap();
}

#if defined(__arm__)
__asm__(".globl _start\n_start:\n\tmov fp, #0\n\tmov lr, #0\n"
    "\tmov r0, sp\n\tbic sp, sp, #7\n\tbl start\n");
#elif defined(__i386__)
__asm__(".globl _start\n_start:\n\txorl %ebp, %ebp\n\tmovl %esp, %eax\n"
    "\tandl $-16, %esp\n\tsubl $12, %esp\n\tpushl %eax\n\tcall start\n");
#else
# error "no start for this processor"
#endif
