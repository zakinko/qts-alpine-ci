#!/bin/sh
# all.sh out
# From the packages of pkgs/ to the update file.  out must not exist.
# Needs /o/419/fw (the official firmware, unpacked by setup.sh), /o/419/nssout
# (nss.sh), and binfmt_misc with qemu-arm for PC1 of the official root.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$1
X=/o/419/fw

mkdir "$out" "$out/m" "$out/m/i" "$out/m/e"
out=$(cd "$out" && pwd)
sh "$here/mkroot.sh"
sh "$here/mksamba.sh" "$X/qp/samba4.tgz" "$out/samba4.tgz" "$out/stage" \
    /o/419/nssout/libnss_winbind.so.2
sh "$here/mkweb.sh" "$X/qp/apache_php5.tgz" "$out/apache_php5.tgz" "$out/stage"
unshare -m sh "$here/mkird.sh" "$out/initrd.img"
unshare -m sh "$here/mkext.sh" "$out/rootfs_ext.img" "$out/stage"
sh "$here/mkparts.sh" "$out/initrd.img" "$out/rootfs_ext.img" \
    "$out/samba4.tgz" "$out/apache_php5.tgz" "$out/parts"
sh "$here/../../x86/build/mkupd.sh" /o/419/t1 TS-419P 4.3.3 20240619 \
    "$out/parts" "$out/TS-419P_20240619-4.3.3.2784-alpine.img"
unshare -m sh -c 'mount -o loop,ro "$1/initrd.img" "$1/m/i" &&
    mount -o loop,ro "$1/rootfs_ext.img" "$1/m/e" &&
    python3 -I "$2/links.py" "$1/m/i" "$1/m/e"' sh "$out" "$here"
