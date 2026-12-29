#!/bin/sh
# pack.sh TREES PARTS OUT: the files of the update, from the trees of mkroot.sh
#	PARTS	the parts of the official update; bzImage and rootfs_ext.tgz are used as they are
#	EXT=FILE	take this rootfs_ext.tgz instead (mkext.sh)
# The initrd is an ext2 image of the size and the inode count that QTS has (ramdisk_size=163840 in
# the boot loader of the machine, which an update does not change).
set -e
[ $# = 3 ] || { echo "usage: $0 TREES PARTS OUT" >&2; exit 1; }
t=$1 p=$2 o=$3
mkdir -p "$o"; rm -f "$o"/*
mke2fs -q -F -t ext2 -m0 -b 1024 -I 128 -N 40000 -g 8192 -O none,ext_attr,dir_index,filetype,sparse_super \
	-d "$t/i" "$o/ird" 159744 2>&1 | grep -v 2038 || :
nice gzip -9nc "$o/ird" > "$o/initrd.boot"; rm "$o/ird"
# no pipe here: a tar that fails would leave a good xz of nothing
( cd "$t/r" && find . ! -name . | sort ) > "$o/list"
tar cf "$o/rootfs2.tar" -C "$t/r" --no-recursion --numeric-owner -T "$o/list"
[ "$(tar tf "$o/rootfs2.tar" | wc -l)" = "$(wc -l < "$o/list")" ] || { echo "rootfs2 is not complete" >&2; exit 1; }
# the unxz of busybox does not know the x86 filter. The 32 MB of dictionary save 1 MB of the partition,
# which is nearly full, and are taken from the memory once at every start; the machines have 1 GB.
nice xz --check=crc32 -T1 --lzma2=preset=6,dict=32MiB < "$o/rootfs2.tar" > "$o/rootfs2.bz"
# with the program that has to do it on the machine
chroot "$t/i" /alp/bin/busybox unxz -c < "$o/rootfs2.bz" | cmp - "$o/rootfs2.tar"
rm "$o/rootfs2.tar" "$o/list"
# the initrd must hold what unpacks it
[ -x "$t/i/alp/bin/busybox" ] && [ -x "$t/i/lib/ld-musl-i386.so.1" ]
cp "$p/bzImage" "$o/"; cp "${EXT:-$p/rootfs_ext.tgz}" "$o/rootfs_ext.tgz"
cd "$o"; for f in bzImage initrd.boot rootfs2.bz rootfs_ext.tgz; do cksum $f > $f.cksum; done
cat *.cksum
