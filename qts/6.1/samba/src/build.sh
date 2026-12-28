#!/bin/sh
#
# build.sh OUT [PART...]: what install.sh puts in, from source and from the packages
#
# Run it as root on the Alpine that the Samba comes from.  OUT gets the same
# directories as this one, samba/ and tree/; copy them over it.  WORK is for the
# build, 3 GB.  Samba is only built as far as the module streams_depot needs.
#
# PART is packages, trashat, nscd or streams_depot; all of them when there is
# none.

set -eu
set -o pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 1 ] || { echo "usage: $0 OUT [PART...]" >&2; exit 1; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
shift
[ $# -gt 0 ] || set -- packages trashat nscd streams_depot
w=${WORK:-$(mktemp -d)}
aports=https://raw.githubusercontent.com/alpinelinux/aports/3.25-stable
rpath=/usr/local/samba/lib:/lib/alpine/lib
jobs=$(nproc)

die()
{
	echo "build.sh: $*" >&2
	exit 1
}

# log NAME COMMAND...: show the output only when it fails
log()
{
	name=$1
	shift
	"$@" > "$w/$name.log" 2>&1 || {
		tail -n 60 "$w/$name.log" >&2
		die "$name"
	}
}

# aport REPOSITORY NAME: the source of a package with its patches, in $w/NAME
aport()
{
	rm -rf "${w:?}/$2"
	mkdir -p "$w/$2"
	cd "$w/$2"
	wget -q "$aports/$1/$2/APKBUILD"
	sed -n '/^sha512sums="/,/^"/p' APKBUILD | sed '1d;$d' |
	    grep -E '\.(patch|tar\.[gx]z)$' > sums
	for f in $(awk '{ print $2 }' sums); do
		case $f in
		*.patch)	wget -q "$aports/$1/$2/$f";;
		*)	wget -q "https://distfiles.alpinelinux.org/distfiles/v3.25/$f";;
		esac
	done
	sha512sum -c sums > /dev/null
	mkdir src
	tar xf ./*.tar.* -C src --strip-components=1
	for f in $(awk '/\.patch$/ { print $2 }' sums); do
		patch -s -d src -p1 < "$f"
	done
}

# as they are in the packages
packages()
{
	mkdir -p "$w/apk/x" "$out/samba/lib/security"
	cd "$w/apk"
	apk fetch -q linux-pam samba-libnss-winbind
	for f in *.apk; do
		tar xzf "$f" -C x 2>/dev/null
	done
	for f in debug deny exec permit; do
		f=$(find x -name "pam_$f.so")
		install -m 755 "$f" "$out/samba/lib/security/"
	done
	f=$(find x -name libnss_winbind.so.2)
	install -m 755 "$f" "$out/samba/lib/"
}

trashat()
{
	gcc -O2 -Wall -Wextra -Wconversion -Werror -fPIC -shared \
	    -Wl,-z,relro,-z,now -o "$out/samba/lib/trashat.so" "$here/trashat.c"
	strip "$out/samba/lib/trashat.so"
}

nscd()
{
	apk add -q bison flex
	aport "$(repository musl-nscd)" musl-nscd
	cd src
	patch -s -p1 < "$here/musl-nscd-eof.patch"
	log nscd-configure ./configure --prefix=/usr --sysconfdir=/etc \
	    --localstatedir=/var
	log nscd make -j"$jobs"
	mkdir -p "$out/tree/usr/sbin"
	strip -o "$out/tree/usr/sbin/nscd" obj/nscd
	chmod 755 "$out/tree/usr/sbin/nscd"
}

# main or community
repository()
{
	apk policy "$1" | sed -n 's,.*/\(main\|community\)$,\1,p' | head -n 1
}

module()
{
	find "$builddir/bin" -type f -name '*streams_depot*.so' | grep .
}

# The recipe of the package, with a make that stops after the module, and
# without the Perl part that comes after it.
streams_depot()
{
	aport main samba
	builddir=$w/samba/src
	(
		sed -i 's/ -flto=auto//' APKBUILD
		set +u
		. ./APKBUILD
		export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security"
		export LDFLAGS="-Wl,--as-needed,-O1,--sort-common"
		log samba-packages apk add $makedepends
		cd "$builddir"
		patch -s -p1 < "$here/vfs_streams_depot-shared-depot.patch"
		make()
		{
			PYTHONHASHSEED=1 python3 ./buildtools/bin/waf build -j"$jobs" \
			    --targets=vfs_streams_depot
		}
		perl()
		{
			module
		}
		log samba build
	)
	f=$(module) || die "no streams_depot.so"
	mkdir -p "$out/samba/lib/vfs"
	strip -o "$out/samba/lib/vfs/streams_depot.so" "$f"
	patchelf --set-rpath $rpath "$out/samba/lib/vfs/streams_depot.so"
	chmod 755 "$out/samba/lib/vfs/streams_depot.so"
}

mkdir -p "$w" "$out/samba/lib"
for part; do
	case $part in
	packages | trashat | nscd | streams_depot)	$part;;
	*)	die "no part $part";;
	esac
done
(cd "$out" && find . -type f -exec ls -l {} +)
