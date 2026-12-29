#!/bin/sh
#
# build.sh: what the VM starts from, into /w/vm
#
# In Alpine, by ci/alpine.sh.  Takes /w/fw of fetch.sh and /w/programs of
# ci/programs.sh.  All of it is of QNAP or has files of QNAP in it.
#
# vm/alpine and vm/official have the same files.
#
#	zImage, v.dtb, ov.gz	the kernel with an initramfs, and what stands in
#				for the board
#	update/			what a firmware update leaves on the disk

set -eu
W=/w
vm=$W/vm
. ci/model/model

step()
{
	echo "== $(date +%T) $*"
}

# sums DIR FILE...: FILE.cksum beside each, as mountall wants it
sums()
{
	(cd "$1"
	shift
	for f; do cksum "$f" > "$f.cksum"; done)
}

apk upgrade -q
apk add -q bash bzip2 clang cpio coreutils dtc e2fsprogs e2fsprogs-extra findutils gzip \
    libdeflate lld mtd-utils-ubi patchelf python3 qemu-arm tar xz binutils
umask 022
x=old/x31/tools
mkdir -p $vm/alpine/update $vm/official/update $W/r2 $W/ird $W/ext $W/rext

step "open the firmware"
python3 -I build/unpack.py $W/fw/ts431k.zip $W/hb
rm $W/fw/ts431k.zip
python3 -I $x/ubi.py $W/hb/rootfs2.ubi $W/ubi > /dev/null
python3 -I $x/ubifs.py $W/ubi/rootfs2 $W/nand > /dev/null
rm -rf $W/ubi
python3 -I ci/model/kimage.py initrd $W/hb/uImage $W/ird.cpio
(cd $W/ird && cpio -idm --quiet < $W/ird.cpio)
tar xzf $W/nand/boot/rootfs2.tgz -C $W/r2
tar xzf $W/nand/boot/rootfs_ext.tgz -O > $W/rext/rootfs_ext.img
debugfs -R "rdump / $W/ext" $W/rext/rootfs_ext.img 2>/dev/null
rmdir $W/ext/lost+found

step "Alpine"
sh old/x31/build/packages.sh $W/ar > /dev/null
cp $W/programs/ldmusl $W/ldmusl
cp -a $W/programs/pk $W/pk
mkdir $W/smb4
tar xf $W/nand/boot/qpkg.tar -O samba4.tbz | tar xjf - -C $W/smb4
mkdir -p $W/run/lib
cp $W/ldmusl $W/run/lib/ld-musl-armhf.so.1
printf '#!/bin/sh\nexec qemu-arm -L %s "$@"\n' $W/run > $W/run-arm
chmod 755 $W/run-arm

step "tree"
sh old/x31/build/tree.sh $W

step "images"
xz -T0 --check=crc32 --arm -9 -c $W/n/ird.cpio > $W/n/ird.xz
python3 -I ci/model/kimage.py make $W/hb/uImage $vm/alpine/zImage --zimage \
    --cmdline "$cmdline" --initrd $W/n/ird.xz
python3 -I ci/model/kimage.py make $W/hb/uImage $vm/official/zImage --zimage \
    --cmdline "$cmdline"
sh ci/qts/mkov.sh $W/n/ird "$conf" $vm/alpine/ov.gz $W/nand/boot/rootfs2.tgz
sh ci/qts/mkov.sh $W/ird "$conf" $vm/official/ov.gz $W/nand/boot/rootfs2.tgz
tar cSf - -C $W/n rootfs_ext.img | xz -T0 -6 > $vm/alpine/update/rootfs_ext.tgz
cp $W/nand/boot/rootfs_ext.tgz $vm/official/update/
cp $W/nand/boot/qpkg.tar $vm/official/update/
mkdir $W/qpkg
tar xf $W/nand/boot/qpkg.tar -C $W/qpkg
rm $W/qpkg/samba4.tbz.sign
cp $W/n/samba4.tbz $W/qpkg/
tar cf $vm/alpine/update/qpkg.tar -C $W/qpkg $(ls -A $W/qpkg)
rm -rf $W/qpkg
for kind in alpine official; do
	board $vm/$kind
	sums $vm/$kind/update rootfs_ext.tgz qpkg.tar
done

# the volume in the flash has 1650 blocks; mkfs.ubifs stops when it is too much
step "does it fit into the flash"
cp $vm/alpine/update/* $W/nand/boot/
bytes=$(stat -c %s $vm/alpine/zImage)
[ "$bytes" -le 33554432 ]
mkfs.ubifs -m 2048 -e 126976 -c 1650 -x none -r $W/nand -o $W/fit.ubifs
echo "$(($(stat -c %s $W/fit.ubifs) / 126976)) of 1650 blocks"
rm $W/fit.ubifs

step "done"
rm -rf $W/hb $W/nand $W/ird $W/ird.cpio $W/r2 $W/ext $W/rext $W/ar $W/n \
    $W/ldmusl $W/pk $W/smb4 $W/nss $W/run $W/run-arm
chmod -R a+rwX $vm
