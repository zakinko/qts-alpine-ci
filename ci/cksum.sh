#!/bin/sh
#
# cksum.sh DIR: compare the files of a firmware with the sums that came along

set -eu
cd "$1"
n=0
for sum in *.cksum; do
	f=${sum%.cksum}
	[ -f "$f" ] || continue
	# the name in it is not always the one of the file
	[ "$(cksum < "$f")" = "$(cut -d' ' -f1,2 "$sum")" ] ||
	    { echo "a file differs from its sum" >&2; exit 1; }
	n=$((n + 1))
done
[ $n -gt 0 ]
echo "$n files, the sums are right"
