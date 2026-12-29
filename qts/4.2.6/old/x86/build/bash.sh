#!/bin/sh
# bash.sh: inside the Alpine x86 build chroot, build the bash that is sh of QTS
# Needs bison flex readline-dev ncurses-dev musl-libintl, and in /src the source, the patches
# bash53-001 to -009 of GNU and patches/bash-qts-source-cwd.patch.
set -e
cd /src
rm -rf bash-5.3; tar xzf bash-5.3.tar.gz; cd bash-5.3
for i in 1 2 3 4 5 6 7 8 9; do patch -f -p0 < ../bash53-00$i; done
patch -f -p1 < ../bash-qts-source-cwd.patch
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic -DSYS_BASHRC='\"/etc/bash/bashrc\"'"
./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl --prefix=/usr --bindir=/bin \
	--with-curses --disable-nls --enable-readline --without-bash-malloc --with-installed-readline
make y.tab.c && make builtins/libbuiltins.a && make -j2
mkdir -p /out/bash; install -s -m 755 bash /out/bash/bash
