#!/bin/sh
# check.sh IRD EXT
# Every library that a program of Alpine needs is there, and for those in RAM it
# is in RAM.  ldap_pass is a program of glibc.
set -eu
ird=$1 ext=$2
bad=0
missing()
{
	tree=$1
	shift
	find "$tree/alp" -type f ! -name ldap_pass | while read -r f; do
		readelf -d "$f" 2>/dev/null |
		    sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | while read -r l; do
			for d; do
				[ ! -e "$d/$l" ] && [ ! -L "$d/$l" ] || continue 2
			done
			echo "$f: no $l"
		done
	done
}
for l in "$(missing "$ird" "$ird/alp/lib" "$ird/alp/usr/lib")" \
    "$(missing "$ext" "$ird/alp/lib" "$ird/alp/usr/lib" "$ext/alp/lib" \
	"$ext/alp/usr/lib")"; do
	[ -z "$l" ] || { echo "$l" >&2; bad=1; }
done
exit $bad
