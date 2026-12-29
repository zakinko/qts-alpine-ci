#!/bin/sh
# mksamba.sh official.tgz out.tgz stage nss
# samba4.tgz of QTS 4.3.3 with our samba-qts.
#	official.tgz	the one of the firmware, for what is not a program
#	stage		gets alp/, the libraries, which mkext.sh puts on the disk
#	nss		libnss_winbind.so.2 for glibc, made by old/x86/nss/build.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
old=$1 out=$2 stage=$3 nss=$4
AR=/o/419/aroot
A=usr/local/samba

t=$(mktemp -d "$out.XXXXXX")
trap 'rm -rf "$t"' EXIT
mkdir "$t/o"
tar xzf "$old" -C "$t/o"
q=$t/o/samba

python3 -I "$here/../../x86/build/take.py" -L $A/lib -L $A/lib/private \
    "$AR" "$t/x" $(cd "$AR"; find $A -type f)
d=$t/x/alp/$A

# programs of QNAP and scripts that other parts of QTS call by these paths
for f in $(cd "$q"; find . -type f ! -path './lib/*' ! -path './share/*'); do
	[ -e "$d/$f" ] || echo "not in ours: $f"
done
# installtgz.sh copies lib/libnss_win* to /usr/lib, for the programs of glibc.
# Our nscd loads the one of musl.  libnss_wins, which asks for names of WINS, is
# gone: it needs the libraries of the old Samba.
mkdir -p "$t/x/alp/usr/lib" "$d/lib"
rm -f "$d"/lib/libnss_wins.so*
mv "$d/lib/libnss_winbind.so.2" "$t/x/alp/usr/lib/"
install -m 755 "$nss" "$d/lib/libnss_winbind.so.2"
# take.py gives a library the name that programs ask for; the full name is a
# second copy
for f in "$d"/lib/*.so.*.* "$d"/lib/private/*.so.*.*; do
	for s in "${f%%.so.*}".so.*; do
		[ "$s" = "$f" ] || [ ! -f "$f" ] || ! cmp -s "$s" "$f" || rm "$f"
	done
done
for p in private var/lock var/locks var/cache var/run; do mkdir -p "$d/$p"; done

mkdir "$t/n"
mv "$d" "$t/n/samba"
rm -rf "$t/x/alp/usr/local"
mkdir -p "$stage"
cp -a "$t/x/alp" "$stage/"
tar cf - -C "$t/n" --sort=name --numeric-owner --owner=0 --group=0 samba |
    nice gzip -9n > "$out"
du -sk "$t/n/samba" "$stage"
ls -l "$out"
