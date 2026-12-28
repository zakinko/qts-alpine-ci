#!/bin/sh
#
# compare.sh GLIBC ROOT: build the programs of "list" in the chroot GLIBC, and
# run them there and in ROOT, which has musl and gcompat
#
# The output and the status have to be the same.

set -u
here=$(cd "$(dirname "$0")" && pwd)
tests=$here/../../tests
glibc=$1 root=$2
dir=/root/compare
ret=0
mkdir -p "$glibc$dir/x" "$root$dir/x"

while read -r name libs; do
	case $name in '#'* | '') continue;; esac
	p=$(basename "$name" .c)
	cp "$tests/$name" "$glibc$dir/$p.c"
	# shellcheck disable=SC2086
	chroot "$glibc" gcc -w -O0 -o "$dir/$p" "$dir/$p.c" $libs || {
		echo "$name: does not compile"
		ret=1
		continue
	}
	cp "$glibc$dir/$p" "$root$dir/$p"
	for r in "$glibc" "$root"; do
		chroot "$r" /bin/sh -c "cd $dir/x && LC_ALL=C timeout 120 ../$p
			echo status \$?" < /dev/null > "$r.out" 2>&1
	done
	if diff "$glibc.out" "$root.out" > "$root.diff"; then
		echo "$name: the same, $(wc -l < "$root.out") lines"
	else
		echo "$name: differs, < glibc, > gcompat"
		head -n 40 "$root.diff"
		ret=1
	fi
done < "$here/list"
exit $ret
