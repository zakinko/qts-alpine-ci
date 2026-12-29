#!/bin/sh
# rpcbind.sh: inside the Alpine x86 build chroot, build rpcbind to run as guest: that of Alpine stops
# when there is no user rpc, and one in /etc/passwd would show up among the users of the NAS.
# Needs autoconf automake libtirpc-dev bsd-compat-headers, and the source in /src.
set -e
V=1.2.9		# of Alpine 3.25; the sha512 is in its APKBUILD
cd /src
rm -rf rpcbind-$V; tar xjf rpcbind-$V.tar.bz2; cd rpcbind-$V
sh autogen.sh
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
export LDFLAGS="-Wl,--as-needed -Wl,-z,now"
./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl --prefix=/alp/usr --bindir=/alp/sbin \
	--sbindir=/alp/sbin --with-rpcuser=guest --with-systemdsystemunitdir=no
make -j2
rm -rf /out/rpcbind; make DESTDIR=/out/rpcbind install
