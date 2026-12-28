#!/bin/sh
#
# Put back what the closed programs of QTS still need after the Alpine
# programs went in.  Run it after the samba install and before mkimg.sh.
#
# $1: tree, $2: samba directory, $3: samba directory of QNAP, $4: pristine tree

[ $# -eq 4 ] || { echo "usage: $0 TREE SAMBA QNAP_SAMBA PRISTINE" >&2; exit 1; }
tree=$1 samba=$2 orig=$3 pri=$4
set -e

# File Station and the notification center use the ICU of QNAP's samba.
# installtgz.sh unpacks samba_third_party to a tmpfs of its own.
cp -a "$orig"/lib/libicuuc.so* "$orig"/lib/libicui18n.so* "$orig"/lib/libicudata.so* \
    "$orig"/lib/samba_third_party "$samba"/lib/

# netmgr opens the libc by its path, /lib64/libc.so.6.
ln -sfn libgcompat.so.0 "$tree/lib/libc.so.6"

# Not the logrotate everybody knows: it cuts its standard input into files.
rm -f "$tree/usr/local/network/bin/logrotate"
cp -a "$pri/usr/local/network/bin/logrotate" "$tree/usr/local/network/bin/logrotate"

# QTS has it without setuid.
chmod 755 "$tree/lib/alpine/bin/fusermount"
