#!/bin/sh
# update.sh dir-of-parts nas-dir
# Put a firmware into a TS-419P of nas.sh that is off and has been set up: the
# kernel and the two roots into its flash, the rest where mountall looks at the
# next start.  The configuration in the flash stays.
# The first partition of the disk is a RAID1 with its superblock at the end, so
# its file system is mounted without md.  Only for one disk.
set -eu
in=$1 d=$2
KERNEL=$((0x200000)) ROOTFS1=$((0x400000)) ROOTFS2=$((0xd00000))

put()
{
	{ cat "$1"; tr '\0' '\377' < /dev/zero; } | head -c "$3" |
	    dd of="$d/flash.img" bs=64k seek=$(($2 / 65536)) \
	    iflag=fullblock conv=notrunc 2>/dev/null
}
put "$in/uImage" $KERNEL $((0x200000))
put "$in/initrd.boot" $ROOTFS1 $((0x900000))
put "$in/rootfs2.img" $ROOTFS2 $((0x300000))
sh "$(dirname "$0")/mkflash.sh" -x "$d/flash.img" "$d" 2>/dev/null

start=$(sfdisk -d "$d/d1.img" | sed -n 's/.*start= *\([0-9]*\),.*/\1/p' | head -1)
m=$(mktemp -d)
trap 'umount "$m" 2>/dev/null || :; rmdir "$m"' EXIT
mount -o "loop,offset=$((start * 512))" "$d/d1.img" "$m"
mkdir -p "$m/update"
rm -rf "$m"/update/*
for f in rootfs_ext.tgz qpkg.tar; do
	cp "$in/$f" "$in/$f.cksum" "$m/update/"
done
df -k "$m" | tail -1
