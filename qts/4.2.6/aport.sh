#!/bin/sh
#
# aport.sh NAME: an aport of old/x86/aports, from /src/NAME into /out/NAME
#
# In the Alpine for x86 of programs.sh, which has put the files there and has
# checked their sums.

set -eu
srcdir=/src/$1 pkgdir=/out/$1
CARCH=x86
CHOST=i586-alpine-linux-musl
CBUILD=$CHOST
JOBS=$(nproc)
# the Makefiles of ProFTPD do not know of each other
[ "$1" != proftpd-qts ] || JOBS=1
MAKEFLAGS=-j$JOBS
CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
CXXFLAGS=$CFLAGS CPPFLAGS=
LDFLAGS="-Wl,--as-needed,-O1,--sort-common -Wl,-z,now"
export CARCH CHOST CBUILD JOBS MAKEFLAGS CFLAGS CXXFLAGS CPPFLAGS LDFLAGS

default_prepare()
{
	cd "$builddir"
	for f in $source; do
		case $f in
		*.patch) patch -p1 -i "$srcdir/$f" ;;
		esac
	done
}

prepare()
{
	default_prepare
}

cd "$srcdir"
. ./APKBUILD
for f in $source; do
	f=${f%%::*}
	case $f in
	*.tar.*) tar xf "${f##*/}" ;;
	esac
done
mkdir -p "$pkgdir"
(prepare)
(cd "$builddir" && build)
(cd "$builddir" && package)

# old/x86/nss/build.sh makes the module for the programs of glibc from these
if [ -d "$builddir/nsswitch" ]; then
	mkdir -p "$pkgdir/src/lib/util"
	cp -R "$builddir/nsswitch" "$pkgdir/src/"
	cp "$builddir/lib/util/dlinklist.h" "$pkgdir/src/lib/util/"
fi
find "$pkgdir" -type f | while read -r f; do
	[ "$(head -c 4 "$f" | od -An -tx1 | tr -d ' ')" != 7f454c46 ] ||
	    strip --strip-unneeded "$f"
done
