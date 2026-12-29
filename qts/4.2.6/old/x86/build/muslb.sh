#!/bin/sh
# muslb.sh: inside the Alpine x86 build chroot, the musl of Alpine with the patches for the QNAP kernel
set -e
V=1.2.6
cd /src/musl
rm -rf musl-$V; tar xzf musl-$V.tar.gz; cd musl-$V
for p in $(sed -n '/^source=/,/"$/p' ../APKBUILD | grep -oE '[A-Za-z0-9._-]+\.patch') qnap-syscall-numbers.patch \
	nscd-socket-of-its-own.patch getentropy-without-getrandom.patch; do
	patch -p1 < ../$p
done
# No -march: without one, configure takes i486, as in the package of Alpine. With pentium-m the compiler
# puts SSE moves into fstatat, which want a stack aligned to 16 bytes, and smbd came with another one.
F="-fstack-clash-protection -Wformat -Werror=format-security"
CFLAGS="$F" LDFLAGS="-Wl,--as-needed,-O1,--sort-common -Wl,-soname,libc.musl-x86.so.1" \
	./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl \
	--prefix=/usr --sysconfdir=/etc --enable-debug
make -j2 lib/libc.so
mkdir -p /out/musl; strip -o /out/musl/ld-musl-i386.so.1 lib/libc.so; chmod 755 /out/musl/ld-musl-i386.so.1
