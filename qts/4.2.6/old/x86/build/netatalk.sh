#!/bin/sh
# netatalk.sh: inside the Alpine x86 build chroot, build netatalk (AFP) for QTS 4.2.6
# Needs acl-dev attr-dev bstring-dev db-dev iniparser-dev libevent-dev libgcrypt-dev meson,
# and in /src the source, netatalk-qts.patch, netatalk-qts-binding.patch, ntlm/qts_ntlm.h
# and files/qts_binding.h, netatalk-reload-at-once.patch, and qts-4.3-home.patch of old/419: 4.2.6 writes [home] and %u as well.
# afpd reads the /etc/afp.conf that QTS writes. PAM, Kerberos, Spotlight and AppleTalk are left out.
set -e
V=4.6.1
cd /src
echo "80540a3a55fa752ee135c0e831c79e6fa1b9aa4885e62fe68b2417ee2a1211d7b2a36f163fe09fa6c3387889990d1d83a10a8aa9fa498a57b628d999a06b5c31  netatalk-$V.tar.xz" | sha512sum -c
rm -rf netatalk-$V; tar xJf netatalk-$V.tar.xz; cd netatalk-$V
cp ../qts_binding.h libatalk/dsi/
patch -p1 < ../netatalk-qts.patch
cp ../qts_ntlm.h etc/uams/
patch -p1 < ../netatalk-qts-binding.patch
patch -p1 < ../qts-4.3-home.patch
patch -p1 < ../netatalk-reload-at-once.patch
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
meson setup --prefix=/alp/usr --sysconfdir=/etc --localstatedir=/var --libdir=lib --sbindir=sbin --buildtype=plain \
	-Ddefault_library=shared -Dwith-acls=true -Dwith-appletalk=false -Dwith-cnid-backends=dbd \
	-Dwith-cracklib=false -Dwith-docs=[] -Dwith-cups=false -Dwith-gssapi=false -Dwith-dtrace=false \
	-Dwith-init-style=none -Dwith-kerberos=false -Dwith-krbV-uam=false -Dwith-init-hooks=false \
	-Dwith-install-hooks=false -Dwith-ldap=false -Dwith-ldsoconf=false -Dwith-libiconv=false \
	-Dwith-lockfile-path=/var/lock -Dwith-overwrite=true -Dwith-pam=false -Dwith-spotlight=false \
	-Dwith-statedir-path=/var -Dwith-tcp-wrappers=false -Dwith-tests=false -Dwith-zeroconf=false . build
ninja -C build -j2
rm -rf /out/netatalk; meson install -C build --destdir /out/netatalk
