#!/bin/sh
#
# tools.sh TREE: openssl, kinit, klist, stunnel and ntpdate without glibc
#
# Run it from the top of this repository, after mva.sh and before slim.sh, on
# the Alpine that the libraries of the tree come from.  Alpine has no package
# of ntpdate, so that one is made from the same release that QTS has.

set -eu
[ $# -eq 1 ] || { echo "usage: $0 TREE" >&2; exit 1; }
t=$(cd "$1" && pwd)
here=$(pwd)
[ -d "$t/lib/alpine/bin" ] || { echo "$0: run mva.sh first" >&2; exit 1; }
[ -f compat/stunnel ] || { echo "$0: not the top of the repository" >&2; exit 1; }
w=$(mktemp -d)
trap 'rm -rf "$w"' EXIT

# put FILE DIR: with the library path of this tree
put()
{
	cp "$1" "$2/${1##*/}.new"
	chmod 755 "$2/${1##*/}.new"
	patchelf --set-rpath /lib/alpine/lib "$2/${1##*/}.new"
	mv -f "$2/${1##*/}.new" "$2/${1##*/}"
}

cd "$w"
apk fetch -q openssl krb5 krb5-libs stunnel
mkdir p
for f in *.apk; do
	tar xzf "$f" -C p 2>/dev/null
done
for f in openssl kinit klist stunnel; do
	put p/usr/bin/$f "$t/lib/alpine/bin"
done
for f in openssl kinit klist; do
	ln -sfn /lib/alpine/bin/$f "$t/usr/bin/$f"
done
rm -f "$t/usr/sbin/stunnel"
install -m 755 "$here/compat/stunnel" "$t/usr/sbin/stunnel"
install -m 755 "$here/compat/ldconfig" "$t/sbin/ldconfig"

# kinit wants these two and their gssrpc.  Nothing else in QTS uses the ones
# of QNAP.
for f in libkadm5srv_mit.so.12 libkdb5.so.10 libgssrpc.so.4; do
	cp -L p/usr/lib/$f $f
	put ./$f "$t/lib/alpine/lib"
	rm -f "$t"/usr/lib/${f%%.so.*}.so*
done
rm -f "$t/usr/lib/libkadm5srv.so"

# QTS never asks for authentication (-a), so there is no need of libcrypto.
# The patch is the one change of QNAP: a NAS that is a NTP server can ask too.
v=ntp-4.2.8p18
wget -q https://downloads.nwtime.org/ntp/4.2.8/$v.tar.gz
echo "cf84c5f3fb1a295284942624d823fffa634144e096cfc4f9969ac98ef5f468e5  $v.tar.gz" |
    sha256sum -c
tar xzf $v.tar.gz
cd $v
patch -p1 < "$here/patches/ntp/0001-ntpdate-use-port-1001.patch"
{
	./configure --prefix=/usr --sysconfdir=/etc --without-ntpsnmpd \
	    --without-sntp --disable-all-clocks --disable-parse-clocks \
	    --disable-debugging --without-crypto --enable-ipv6 \
	    --with-yielding-select=yes \
	    CFLAGS='-Os -fstack-protector-strong -std=gnu17' &&
	make -C sntp/libopts && make -C libntp && make -C ntpdate
} > ../ntp.log 2>&1 || { tail ../ntp.log >&2; exit 1; }
strip ntpdate/ntpdate
install -m 755 ntpdate/ntpdate "$t/lib/alpine/bin/ntpdate"
ln -sfn /lib/alpine/bin/ntpdate "$t/sbin/ntpdate"
ls -l "$t"/lib/alpine/bin/openssl "$t"/lib/alpine/bin/kinit \
    "$t"/lib/alpine/bin/klist "$t"/lib/alpine/bin/stunnel \
    "$t"/lib/alpine/bin/ntpdate
