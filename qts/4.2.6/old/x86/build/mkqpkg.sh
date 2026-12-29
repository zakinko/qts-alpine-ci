#!/bin/sh
# mkqpkg.sh OFFICIAL.tar PHP SAMBA.tgz OUT: qpkg.tar of QTS 4.2.6 with the parts of Alpine, and
# its check sum. PHP is a php command of 8.3; it mends the scripts of the two web applications.
#	WEB=FILE	apache_php5.tgz, for the models whose qpkg.tar has it (TS-439); others use mkext.sh
set -eo pipefail
[ $# = 4 ] || { echo "usage: $0 OFFICIAL.tar PHP SAMBA.tgz OUT" >&2; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); q=$1 php=$2 smb=$3 out=$4
t=$(mktemp -d "$out.XXXXXX"); trap 'rm -rf "$t"' EXIT
mkdir "$t/q"; tar xf "$q" -C "$t/q"
tgz() { tar cf - -C "$1" --sort=name --numeric-owner "$2" | nice gzip -9n > "$3"; }
for n in musicstation photostation2 medialibrary; do
	mkdir "$t/$n"; tar xzf "$t/q/$n.tgz" -C "$t/$n"
	sh "$h/phpfix.sh" "$php" "$t/$n"
	tgz "$t/$n" "$(ls "$t/$n")" "$t/q/$n.tgz"; rm -rf "$t/$n"
done
# the avahi that replaces mDNSResponderPosix once the disks are there. Nothing of QTS asks it over D-Bus.
if [ -e "$t/q/avahi0630.tgz" ]; then
	mkdir "$t/a"; tar xzf "$t/q/avahi0630.tgz" -C "$t/a"
	[ -f "$t/a/usr/sbin/avahi-daemon" ]
	ln -sf /alp/usr/sbin/avahi-daemon "$t/a/usr/sbin/avahi-daemon"
	(cd "$t/a" && tar cf - --sort=name --numeric-owner *) | nice gzip -9n > "$t/q/avahi0630.tgz"
fi
cp "$smb" "$t/q/samba4.tgz"
if [ -e "$t/q/apache_php5.tgz" ]; then cp "${WEB:?}" "$t/q/apache_php5.tgz"; else [ -z "$WEB" ]; fi
tar cf "$out" -C "$t/q" --sort=name --numeric-owner $(ls "$t/q")
# in a subshell, or the trap does not find what it removes
( cd "$(dirname "$out")"; cksum "$(basename "$out")" > "$(basename "$out").cksum"; ls -l "$(basename "$out")" )
