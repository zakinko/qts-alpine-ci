/*
 * The functions for the compression of TLS, in an OpenSSL without it.
 *
 * Python and stunnel of QTS name them, and the libcrypto of Alpine, built
 * with no-comp, does not have them.  Without a method nothing compresses.
 */
#include <stddef.h>

typedef struct comp_method_st COMP_METHOD;

/* COMP_CTX_new(3): NULL if the method is not available. */
COMP_METHOD *
COMP_zlib(void)
{
	return NULL;
}

/* NID_undef. */
int
COMP_get_type(const COMP_METHOD *meth)
{
	(void)meth;
	return 0;
}
