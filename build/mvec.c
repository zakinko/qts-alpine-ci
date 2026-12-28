/* the only function of libmvec that QTS uses, in fio */
#include <emmintrin.h>
#include <math.h>
__m128d _ZGVbN2vv_pow(__m128d x, __m128d y)
{
	double a[2], b[2];

	_mm_storeu_pd(a, x);
	_mm_storeu_pd(b, y);

	return _mm_set_pd(pow(a[1], b[1]), pow(a[0], b[0]));
}
