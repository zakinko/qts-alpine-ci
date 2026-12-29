/*
 * atomic64.c - what afpd needs of libatomic
 *
 * GCC has no 64 bit atomics for ARMv5 and calls these, and the cross compiler of
 * Alpine comes without libatomic.  libgcc has the compare and swap, which is
 * __kuser_cmpxchg64 of the kernel (helper version 5, in Linux since 3.1).
 * All of them are sequentially consistent, whatever the caller asks for.
 */
#include <stdint.h>

uint64_t fetch_add(volatile void *, uint64_t, int) __asm__("__atomic_fetch_add_8");
uint64_t exchange(volatile void *, uint64_t, int) __asm__("__atomic_exchange_8");
uint64_t load(const volatile void *, int) __asm__("__atomic_load_8");

uint64_t
fetch_add(volatile void *p, uint64_t n, int order)
{
	volatile uint64_t *q = p;
	uint64_t old;

	(void)order;
	do {
		old = *q;
	} while (!__sync_bool_compare_and_swap(q, old, old + n));
	return old;
}

uint64_t
exchange(volatile void *p, uint64_t n, int order)
{
	volatile uint64_t *q = p;
	uint64_t old;

	(void)order;
	do {
		old = *q;
	} while (!__sync_bool_compare_and_swap(q, old, n));
	return old;
}

uint64_t
load(const volatile void *p, int order)
{

	(void)order;
	return __sync_val_compare_and_swap((volatile uint64_t *)p, 0, 0);
}
