#!/bin/sh
#
# compare.sh GLIBC ROOT: build the programs of "list" in the chroot GLIBC, and
# run them there and in ROOT, which has musl and gcompat
#
# The output and the status have to be the same.  known/NAME.sed has the
# differences that we know: it makes the output of glibc from the other one.

set -u
here=$(cd "$(dirname "$0")" && pwd)
tests=$here/../../tests
glibc=$1 root=$2
dir=/root/compare
ret=0
mkdir -p "$glibc$dir/x" "$root$dir/x"

while read -r name options; do
	case $name in '#'* | '') continue;; esac
	p=$(basename "$name" .c)
	cp "$tests/$name" "$glibc$dir/$p.c"
	# shellcheck disable=SC2086
	chroot "$glibc" gcc -w -O0 -D_GNU_SOURCE -o "$dir/$p" \
	    "$dir/$p.c" $options || {
		echo "$name: does not compile"
		ret=1
		continue
	}
	cp "$glibc$dir/$p" "$root$dir/$p"
	for r in "$glibc" "$root"; do
		chroot "$r" /bin/sh -c "cd $dir/x && LC_ALL=C timeout -k 10 120 ../$p
			echo status \$?" < /dev/null > "$r.out" 2>&1
	done
	known=
	if [ -f "$here/known/$p.sed" ]; then
		known=", but for the known"
		cp "$root.out" "$root.raw"
		sed -f "$here/known/$p.sed" "$root.raw" > "$root.out"
		! cmp -s "$root.raw" "$root.out" || known=", known/$p.sed has no use"
	fi
	if grep -qE '^status (124|137)$' "$glibc.out" "$root.out"; then
		echo "$name: not done in 120 s"
		ret=1
	elif diff "$glibc.out" "$root.out" > "$root.diff"; then
		echo "$name: the same, $(wc -l < "$root.out") lines$known"
	else
		echo "$name: differs, < glibc, > gcompat"
		head -n 40 "$root.diff"
		ret=1
	fi
done < "$here/list"
exit $ret
