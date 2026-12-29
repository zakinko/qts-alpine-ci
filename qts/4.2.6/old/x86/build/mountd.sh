#!/bin/sh
# mountd.sh: inside the Alpine x86 build chroot, build the rpc.mountd that knows the shares of QTS.
# Needs autoconf automake libtool bsd-compat-headers libevent-dev libtirpc-dev sqlite-dev util-linux-dev,
# and in /src the source and the patches of Alpine 3.25 and nfs/*.patch.
set -e
V=2.6.4
cd /src
rm -rf nfs-utils-$V; tar xJf nfs-utils-$V.tar.xz; cd nfs-utils-$V
for p in musl-getservbyport musl-stat64 include-unistd qts-shares bind-mount-exports; do patch -p1 < ../$p.patch; done
autoreconf -vif
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
export LDFLAGS="-Wl,--as-needed -Wl,-z,now"
# The other programs are those of Alpine, so what only they need is left out.
./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl --prefix=/usr --sysconfdir=/etc \
	--without-tcp-wrappers --with-rpcgen=internal --enable-ipv6 --disable-nfsv4 --disable-nfsv41 --enable-uuid --disable-gss \
	--enable-static=no
make -j2 -C support; make -j2 -C utils/mountd
mkdir -p /out/nfs; install -s -m 755 utils/mountd/mountd /out/nfs/rpc.mountd
