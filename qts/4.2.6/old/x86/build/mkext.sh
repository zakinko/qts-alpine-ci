#!/bin/sh
# mkext.sh OFFICIAL.tgz WEB.tgz OUT.tgz: rootfs_ext.tgz with another apache_php5.tgz, as root.
# It has to be this file: in qpkg.tar it would stay on the disks after going back to the official
# firmware, and Qthttpd.sh prefers what is there.
set -eo pipefail
[ $# = 3 ] || { echo "usage: $0 OFFICIAL.tgz WEB.tgz OUT.tgz" >&2; exit 1; }
t=$(mktemp -d "$3.XXXXXX"); trap 'umount "$t/m" 2>/dev/null || :; rm -rf "$t"' EXIT
mkdir "$t/m"; tar xzf "$1" -C "$t"
mount -o loop "$t/rootfs_ext.img" "$t/m"
f=$t/m/opt/source/apache_php5.tgz; [ -f "$f" ]; cat "$2" > "$f"; cmp "$2" "$f"
# the image is packed as it is: what was deleted would be packed too
dd if=/dev/zero of="$t/m/zero" bs=1M 2>/dev/null || :; rm "$t/m/zero"
umount "$t/m"; e2fsck -fn "$t/rootfs_ext.img"
tar cf - -C "$t" --owner=0 --group=0 --numeric-owner rootfs_ext.img | nice gzip -9n > "$3"
# in a subshell, or the trap does not find what it removes
( cd "$(dirname "$3")"; cksum "$(basename "$3")" > "$(basename "$3").cksum"; ls -l "$(basename "$3")" )
