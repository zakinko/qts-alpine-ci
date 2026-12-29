#!/bin/sh
# mkflash.sh dir-of-parts out     the 16 MiB flash of a TS-419P
# mkflash.sh -x flash.img dir     what U-Boot would read from it into dir
# The places are those of "cat /proc/mtd" of QTS 4.3.3.
set -eu
KERNEL=$((0x200000)) ROOTFS1=$((0x400000)) ROOTFS2=$((0xd00000))
CONFIG=$((0xc0000))

if [ "$1" = -x ]; then
	dd if="$2" of="$3/uImage" bs=64k skip=$((KERNEL / 65536)) count=32
	dd if="$2" of="$3/initrd.boot" bs=64k skip=$((ROOTFS1 / 65536)) count=144
	exit
fi
in=$1 out=$2
put() { dd if="$1" of="$out" bs=64k seek=$(($2 / 65536)) conv=notrunc; }
dd if=/dev/zero bs=1M count=16 | tr '\0' '\377' > "$out"
put "$in/uImage" $KERNEL
put "$in/initrd.boot" $ROOTFS1
put "$in/rootfs2.img" $ROOTFS2
t=$(mktemp)
trap 'rm -f "$t"' EXIT
truncate -s 1280k "$t"
mke2fs -q -F -t ext2 -b 1024 -O ^resize_inode,^dir_index,^ext_attr,^large_file "$t"
put "$t" $CONFIG
