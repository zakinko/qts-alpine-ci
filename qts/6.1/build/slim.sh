#!/bin/sh
#
# slim.sh TREE SAMBA: take out of /lib/alpine what nothing can reach
#
# A program is reached by a symbolic link or by its path in a script.  A
# library is reached when a program that stays needs it, directly or through
# another one, when a link outside points to it, or when Samba needs it: its
# programs look in /lib/alpine/lib too.

die()
{
	echo "slim.sh: $*" >&2
	exit 1
}

needed()
{
	readelf -d "$@" 2>/dev/null |
	    sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | sort -u
}

[ $# -eq 2 ] || die "usage: slim.sh TREE SAMBA"
samba=`cd "$2" && pwd` || exit 1
[ -f "$samba/sbin/smbd" ] || die "no Samba in $2"
cd "$1" || exit 1
[ -d lib/alpine/bin ] && [ -d lib/alpine/lib ] || die "no lib/alpine in $1"
command -v readelf > /dev/null || die "no readelf"
# without this option it finds nothing, and all that is in use would go
grep -q --exclude-dir=alpine x /dev/null 2> /dev/null
[ $? -eq 1 ] || die "no grep of GNU"
list=`mktemp` || exit 1
trap 'rm -f "$list"' EXIT

{
	find . -type l | while read -r l; do readlink "$l"; done | grep 'lib/alpine/'
	grep -rIhoE '/lib/alpine/(bin|lib)/[][A-Za-z0-9_.+-]+' --exclude-dir=alpine . "$samba"
} | sed 's,.*lib/alpine/,,' | sort -u > "$list"

for f in lib/alpine/bin/*; do
	grep -qxF "bin/${f##*/}" "$list" && continue
	stat -c 'out %s %n' "$f"
	rm -f "$f"
done

elf=`find "$samba" -type f; grep -rl /lib/alpine/lib --exclude-dir=alpine \
    bin sbin lib usr`
need=`needed lib/alpine/bin/* $elf; sed -n 's,^lib/,,p' "$list"`
while :; do
	more=`{ echo "$need"; for l in $need; do
		[ ! -f lib/alpine/lib/$l ] || needed lib/alpine/lib/$l
	done; } | sort -u`
	[ "$more" != "$need" ] || break
	need=$more
done
for f in lib/alpine/lib/*; do
	[ -f "$f" ] || continue
	echo "$need" | grep -qxF "${f##*/}" && continue
	stat -c 'out %s %n' "$f"
	rm -f "$f"
done
