#!/bin/sh
#
# mkdisk.sh DIR OUT.gz: a boot disk for the VM with the files of DIR in both slots
#
# The first partition with GRUB is p1.gz, from a boot disk of QTS.  GRUB finds
# the slots by their labels.  Without p1.gz the partition has only the grubenv
# that QTS wants to see: then the VM has to be given the kernel.  It all happens
# in $W (/w).

umask 022
cd "${W:-/w}" || exit 1
[ $# -eq 2 ] || { echo "usage: $0 DIR OUT.gz" >&2; exit 1; }
disk=t.disk
slot=$((224 * 1024))	# KB

die()
{
	rm -f "$disk" p2.tmp
	echo "$*" >&2
	exit 1
}

# FAT16 like the one of the NAS, with the entry 0 of GRUB
grubenv()
{
	rm -f p1.tmp
	truncate -s 16M p1.tmp
	{
		printf '# GRUB Environment Block\nsaved_entry=0\n'
		head -c 1024 /dev/zero | tr '\0' '#'
	} | head -c 1024 > grubenv
	mkfs.fat -F 16 -n EFI p1.tmp > /dev/null && mmd -i p1.tmp ::/grub &&
	    mcopy -i p1.tmp grubenv ::/grubenv && gzip -1 < p1.tmp > p1.gz ||
	    die "p1.gz"
	rm -f p1.tmp grubenv
}

[ -s p1.gz ] || grubenv
rm -rf d.tmp
mkdir -p d.tmp && cp -r "$1" d.tmp/boot || die "no $1"
rm -f "$disk"
truncate -s 4G "$disk"
sgdisk -n1:2048:34815 -n2:34816:493567 -n3:493568:952319 -n5:952320:968703 \
    -n6:968704:985087 "$disk" > /dev/null || die "sgdisk"
zcat p1.gz | dd of="$disk" bs=512 seek=2048 conv=notrunc 2>/dev/null
for o in 952320 968704; do
	mke2fs -q -t ext2 -E offset=$((o * 512)) "$disk" 8M || die "mke2fs"
done
for p in 2:34816 3:493568; do
	mke2fs -q -t ext2 -b 1024 -N 1024 -m 0 -L "QTS_BOOT_PART${p%:*}" \
	    -d d.tmp -E offset=$((${p#*:} * 512)) "$disk" ${slot}k || {
		ls -la "$1"
		die "does not fit into $slot KB"
	}
done
dd if="$disk" of=p2.tmp bs=512 skip=34816 count=458752 2>/dev/null
dumpe2fs -h p2.tmp 2>/dev/null | grep -i '^free blocks\|volume name'
dd if="$disk" bs=1M count=482 2>/dev/null | gzip -1 > "$2"
rm -rf d.tmp p2.tmp "$disk"
