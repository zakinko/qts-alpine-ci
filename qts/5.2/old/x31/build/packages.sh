#!/bin/sh
# packages.sh DIR: an Alpine for armv7 in DIR with the packages that go into
# QTS 5.2, on any Alpine that has apk.  gcc and the headers are only for the
# compiler: musl.sh, and the module that tree.sh makes.
# packages.sh DIR dev: also what aport.sh needs.
# packages.sh -l: only their names.
set -eu
names="musl busybox bash tar bzip2 coreutils util-linux-misc partx acl attr
    rsync wget lsof zip unzip screen inotify-tools usbutils ethtool dosfstools
    exfatprogs parted sysstat libjpeg-turbo-utils jq logrotate iw
    wireless-tools radvd ca-certificates-bundle stunnel libtirpc
    libcap2 libevent libuuid acl-libs bstring db iniparser
    libgcrypt gnutls libldap sqlite-libs libformw libpanelw nss-pam-ldapd"
if [ "$1" = -l ]; then
	echo $names
	exit
fi
more=
[ "${2:-}" != dev ] || more="acl-dev attr-dev bsd-compat-headers bstring-dev
    db-dev gnutls-dev iniparser-dev keyutils-dev libcap-dev libevent-dev
    libgcrypt-dev libstdc++-dev libtirpc-dev musl-libintl musl-nscd-dev openldap-dev popt-dev
    readline-dev sqlite-dev util-linux-dev zlib-dev"
m=https://dl-cdn.alpinelinux.org/alpine/v3.25
mkdir -p "$1/etc/apk/keys"
cp -L /usr/share/apk/keys/*.pub "$1/etc/apk/keys/"
apk --root "$1" --initdb --arch armv7 --no-scripts --no-cache \
    --repositories-file /dev/null -X $m/main -X $m/community add \
    $names gcc linux-headers musl-dev $more
