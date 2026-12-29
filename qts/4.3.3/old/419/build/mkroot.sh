#!/bin/sh
# mkroot.sh
# /o/419/aroot: the packages of the firmware, installed by apk from our own
# repository.  Alpine has no armel, so nothing can come from its mirrors.
set -eu
AR=/o/419/aroot
rm -rf "$AR"
mkdir -p "$AR"
apk --root "$AR" --arch armel --initdb --no-cache --no-scripts --allow-untrusted \
    --repositories-file /dev/null -X /o/419/pkgs/main -X /o/419/pkgs/community add \
    musl busybox bash tar bzip2 coreutils openssl acl attr lsof openssh-qts \
    curl wget rsync stunnel ethtool samba-qts musl-nscd nss-pam-ldapd \
    netatalk-qts zip unzip screen inotify-tools pidof-qts apache-qts php-qts \
    rpcbind-qts nfs-qts avahi-qts proftpd-qts "$@"
# Some packages carry a RUNPATH: a directory of the build machine, or /usr/lib,
# where QTS has libraries of glibc with the same names.  /etc/ld-musl-arm.path
# says where to look.
find "$AR" -type f \( -perm -100 -o -name '*.so*' \) | while read -r f; do
	readelf -d "$f" 2>/dev/null | grep -q 'R\(UN\)*PATH' || continue
	patchelf --remove-rpath "$f"
done
# the certificates of Alpine (ca-certificates-bundle of the build machine)
mkdir -p "$AR/etc/ssl/certs"
cp -L /etc/ssl/certs/ca-certificates.crt "$AR/etc/ssl/certs/"
