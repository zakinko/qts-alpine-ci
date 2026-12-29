#!/bin/sh
# ossh.sh: inside the Alpine x86 build chroot, build OpenSSH for kernels older than 3.5
# The seccomp sandbox of 10.x needs PR_SET_NO_NEW_PRIVS and the filter mode, both new in 3.5,
# and exits without them. rlimit is the sandbox upstream has for systems without a better one.
set -e
V=10.6p2
cd /src
rm -rf openssh-$V; tar xzf openssh-$V.tar.gz; cd openssh-$V
cp ../qts_binding.h .
for p in rlimit-sandbox-on-linux qts-admin qts-connlog qts-binding disable-forwarding-by-default sshd-flavor disable-fzero-call-used-regs-used-on-ppc64le; do
	patch -p1 < ../$p.patch
done
autoreconf
CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl \
	--prefix=/alp/usr --sysconfdir=/etc/ssh --libexecdir=/alp/usr/lib/ssh \
	--with-pid-dir=/var/run --with-cflags="$CFLAGS" --with-ldflags="-Wl,--as-needed -Wl,-z,now" \
	--disable-utmp --disable-wtmp --disable-lastlog \
	--with-privsep-path=/var/empty --with-privsep-user='[sshd]' \
	--with-default-path=/bin:/sbin:/usr/bin:/usr/sbin:/usr/local/bin:/usr/local/sbin \
	--without-kerberos5 --without-pam --without-libedit --with-sandbox=rlimit
grep -i sandbox config.h
make -j2
rm -rf /out/openssh; make DESTDIR=/out/openssh install-nokeys
