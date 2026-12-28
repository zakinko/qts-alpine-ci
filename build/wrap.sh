#!/bin/sh
#
# wrap.sh [TREE]: put wrappers/ in place of the links that mva.sh makes in
# /usr/bin.  They call the program in /lib/alpine/bin.

tree=${1:-${W:-/w}/qb}
here=`cd "\`dirname "$0"\`/../wrappers" && pwd` || exit 1
[ -d "$tree/lib/alpine/bin" ] || { echo "$0: run mva.sh first" >&2; exit 1; }

for f in "$here"/*; do
	n=`basename "$f"`
	[ -x "$tree/lib/alpine/bin/$n" ] || { echo "$0: no $n" >&2; exit 1; }
	cp "$f" "$tree/usr/bin/$n.new" || exit 1
	chmod 755 "$tree/usr/bin/$n.new"
	mv -f "$tree/usr/bin/$n.new" "$tree/usr/bin/$n" || exit 1
done
