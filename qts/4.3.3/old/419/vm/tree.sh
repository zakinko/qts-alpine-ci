#!/bin/sh
# tree.sh image dir
# The tree that QTS sees once its disk is mounted: the root of the flash, with
# /home and /usr from rootfs_ext.
# Programs in it run through binfmt_misc, see arm.sh.
set -eu
mount --make-rprivate /
T=$2
M=/o/419/m2
mkdir -p "$T" "$M"
mount -o loop,ro "$1" "$M"
cp -a "$M/." "$T/"
umount "$M"
mount -o loop,ro /o/419/fw/e/rootfs_ext.img "$M"
mkdir -p "$T/mnt/ext"
cp -a "$M/." "$T/mnt/ext/"
umount "$M"
rm -rf "$T/home" "$T/usr"
ln -s mnt/ext/home "$T/home"
ln -s mnt/ext/usr "$T/usr"

# what mountall does to rootfs_ext
F=/o/419/fw
cp -p $F/i/usr/lib/libcrypto.so.1.0.0 "$T/usr/lib/"
for n in libcrypto.so libcrypto.so.0 libcrypto.so.6; do
	ln -sf libcrypto.so.1.0.0 "$T/usr/lib/$n"
done
mkdir -p "$T/share/CACHEDEV1_DATA" "$T/mnt/HDA_ROOT/update_pkg"
cp -p $F/qp/*.tgz "$T/mnt/HDA_ROOT/update_pkg/"

echo "$T ready"
