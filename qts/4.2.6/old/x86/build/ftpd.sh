#!/bin/sh
# ftpd.sh PROFTPD ALPINE OUT: put the proftpd of proftpd-qts in the trees of mkroot.sh. mod_qts does
# what QTS had libtrash for, a library of glibc that this program cannot load.
set -e
[ $# = 3 ] || { echo "usage: $0 PROFTPD ALPINE OUT" >&2; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); p=$1 a=$2 o=$3
[ -f "$o/r/usr/local/sbin/proftpd" ]
rm -f "$o/r/usr/local/sbin/proftpd"
cp "$p" "$o/r/usr/local/sbin/proftpd"; chmod 755 "$o/r/usr/local/sbin/proftpd"
libs=$(python3 -I "$h/take.py" -n "$o/r/alp/usr/lib" "$a" "$p")
[ -z "$libs" ] || python3 -I "$h/take.py" "$a" "$o/r" $libs
f=$o/i/etc/init.d/ftp.sh
[ "$(grep -c 'LD_PRELOAD=/usr/local/lib/libtrash.so ' "$f")" = 1 ] || { echo "$f: not the script of 4.2.6" >&2; exit 1; }
sed -i 's#LD_PRELOAD=/usr/local/lib/libtrash.so ##' "$f"
sh -n "$f"
