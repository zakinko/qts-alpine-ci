#!/bin/sh
#
# run.sh GLIBC ROOT: build the C files here in the chroot GLIBC and run
# them in GLIBC and in ROOT.  Both must give the same status.

glibc=$1
root=$2
dir=/root/undefined.$$
here=$(dirname "$0")
ret=0

mkdir "$glibc$dir" "$root$dir" || exit 1
trap 'rm -rf "$glibc$dir" "$root$dir"' EXIT

cp "$here"/*.c "$glibc$dir/"
chroot "$glibc" sh -e -c "cd $dir
	echo 'void missing(void) {}' | gcc -shared -fPIC -o libm1.so -x c -
	echo 'extern void missing(void); void f(void) { missing(); }' |
	    gcc -shared -fPIC -Wl,-z,lazy -o lib.so -x c -
	for p in strptime clock; do
		gcc -Wall -Wextra -D_GNU_SOURCE -o \$p \$p.c -lpthread
	done
	for bind in lazy now; do
		gcc -Wl,-z,\$bind -Wl,-rpath,$dir -o \$bind undefined.c \
		    -Wl,--no-as-needed -L. -lm1
	done
	echo 'void other(void) {}' | gcc -shared -fPIC -o libm1.so -x c -" ||
    exit 1
cp "$glibc$dir"/* "$root$dir/"

check()
{
	want=$1
	shift
	for r in "$glibc" "$root"; do
		chroot "$r" "$@" > /dev/null 2>&1
		got=$?
		[ $got -eq "$want" ] && continue
		echo "$r: $*: $got, not $want"
		ret=1
	done
}

check 0 $dir/lazy
check 127 $dir/lazy call
check 2 $dir/lazy now $dir/lib.so
check 0 $dir/lazy lazy $dir/lib.so
check 127 $dir/now
for zone in UTC JST-9 EST5EDT; do
	check 0 env TZ=$zone $dir/strptime
done
check 0 $dir/clock
[ $ret -ne 0 ] || echo ok
exit $ret
