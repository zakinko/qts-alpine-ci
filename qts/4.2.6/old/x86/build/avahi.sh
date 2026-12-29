#!/bin/sh
# avahi.sh: inside the Alpine x86 build chroot, build avahi-daemon, and nothing else of avahi, to run as
# guest: QTS has no user avahi, and one in /etc/passwd would show up among the users of the NAS.
# No chroot, as in the avahi of QNAP: the helper for it is forked as guest, and the configuration of QTS
# allows guest three processes (rlimit-nproc=3), which dbus-daemon and portmap have used up already. The
# limit stays, and then it means that avahi-daemon can start nothing.
# Needs autoconf automake libtool gettext-dev expat-dev libcap-dev libdaemon-dev xz, and the source in /src.
set -e
V=0.9-rc5	# of Alpine 3.25; the sha512 is in its APKBUILD
cd /src
rm -rf avahi-$V; tar xzf avahi-$V.tar.gz; cd avahi-$V
autoreconf -if
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
export LDFLAGS="-Wl,--as-needed -Wl,-z,now -lintl"
# there is no --disable-chroot: it is left out only where the system has no chroot()
ac_cv_func_chroot=no ./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl \
	--prefix=/alp/usr --sysconfdir=/etc --localstatedir=/var --runstatedir=/run --with-distro=none \
	--with-avahi-user=guest --with-avahi-group=guest --disable-autoipd --disable-dbus --disable-glib \
	--disable-gobject --disable-introspection --disable-libevent --disable-qt3 --disable-qt4 --disable-qt5 \
	--disable-gtk --disable-gtk3 --disable-libsystemd --disable-mono --disable-monodoc --disable-doxygen-doc \
	--disable-python --disable-gdbm --disable-dbm --disable-manpages --disable-xmltoman --disable-static
if grep -q 'define ENABLE_CHROOT' config.h; then exit 1; fi
make -j2
rm -rf /out/avahi; make DESTDIR=/out/avahi install
