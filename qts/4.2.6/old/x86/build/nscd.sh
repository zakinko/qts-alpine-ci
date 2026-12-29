#!/bin/sh
# nscd.sh: inside the Alpine x86 build chroot: the nscd of Alpine with our patch, and ldap_pass, a program for the
# glibc of QTS. In /src: musl-nscd/ (the APKBUILD, its source and nscd-eof.patch), ldap_pass.c, and in qts/ the
# libuLinux_config.so.0.0 and the libc.so.6 of QTS. Needs bison flex musl-nscd-dev.
set -e
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
cd /src/musl-nscd
. ./APKBUILD
tar=$(ls *.tar.*); d=$(tar tf $tar | head -1 | cut -d/ -f1); rm -rf $d; tar xf $tar; cd $d
patch -p1 < ../nscd-eof.patch
./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var
make -j2
mkdir -p /out/nscd; strip -o /out/nscd/nscd obj/nscd
cd /src
gcc -std=gnu11 -Os -march=i486 -Wall -Wextra -Werror -ffreestanding -nostdlib -no-pie -fno-pic -fno-stack-protector \
	-Wl,-dynamic-linker,/lib/ld-linux.so.2 -Wl,--hash-style=sysv -Wl,--allow-shlib-undefined -Wl,-z,defs \
	ldap_pass.c qts/libuLinux_config.so.0.0 qts/libc.so.6 -o /out/nscd/ldap_pass
readelf -dW /out/nscd/ldap_pass | grep NEEDED
