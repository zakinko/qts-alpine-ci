#!/bin/sh
#
# mkimg.sh [TREE]: the boot files of a tree, $W/n/boot
#
# Run it as build/mkimg.sh of a checkout: it puts in what tools.sh makes, when
# the tree has not got it yet, and runs slim.sh after that.
#
# Uses, all in $W (/w): smb/samba (samba4.tbz is made of it), qpk/ (the other
# packages) and hb/ (the /boot of QTS).  There is no key and no board in the
# result, finish.sh puts them in.  A file that is not from QNAP any more has no
# signature here.  QTS does not ask for the one of samba4.tbz, which is ours; it
# checks the other packages as before.  Level 9 is what QTS uses itself, its
# 64 MB window saves 4%.

umask 022
top=`cd "\`dirname "$0"\`/.." && pwd` || exit 1
W=${W:-/w}
cd "$W" || exit 1
tree=${1:-qb}
rm -f img.ok img.bad

die()
{
	echo "$*" | tee img.bad >&2
	exit 1
}

lzma()
{
	xz --format=lzma -9
}

# everything that is not in rootfs2.bz; mnt/ext comes from rootfs_ext.tgz
initrd()
{
	find . -path ./usr -prune -o -path ./home -prune -o \
	    -path ./mnt/ext/opt/source/apache_php5.tgz -prune -o \
	    -path ./mnt/ext/debug_flag -prune -o \
	    -path ./mnt/ext/addon_flag -prune -o -print |
	    cpio -o -H newc 2>/dev/null
}

# QTS installs a package that is not in TGZ_LIST without a check.  Take
# samba4.tbz out of it and leave everything else as it is.
skip_samba()
{
	v=$tree/etc/init.d/cs_fw_verify.sh
	sed '/^TGZ_LIST="/s/ samba4\.tbz / /' qts/etc/init.d/cs_fw_verify.sh > v.new
	[ "`grep -cvxFf qts/etc/init.d/cs_fw_verify.sh v.new`" = 1 ] ||
	    die "TGZ_LIST changed"
	cmp -s $v qts/etc/init.d/cs_fw_verify.sh || cmp -s $v v.new ||
	    die "cs_fw_verify.sh in $tree is not the one of QNAP"
	cat v.new > $v
	rm -f v.new
}

# The link of ntpdate is the last thing that tools.sh does.
tools()
{
	[ "`readlink $tree/sbin/ntpdate`" != /lib/alpine/bin/ntpdate ] || return 0
	(cd "$top" && sh build/tools.sh "$W/$tree") || die "tools.sh"
	sh "$top/build/slim.sh" "$W/$tree" smb/samba || die "slim.sh"
}

grep -q " $W/$tree/" /proc/mounts && die "something is mounted in $tree"
[ ! -e "$tree/etc/unofficial-fw.pem" ] || die "a key in $tree"
tools
skip_samba

rm -rf n
mkdir -p n/boot || die "n/boot"
cp hb/bzImage* hb/rootfs_ext* hb/initrd.boot.sig hb/initrd.boot.sig.* n/boot/

(cd smb && tar cf - samba) | lzma > qpk/samba4.tbz
rm -f qpk/samba4.tbz.sign
(cd qpk && tar cf ../n/boot/qpkg.tar *) || die "qpkg.tar"
(cd "$tree" && tar cf - home usr) | lzma > n/boot/rootfs2.bz
(cd "$tree" && initrd) | lzma > n/boot/initrd.boot

for f in rootfs2.bz initrd.boot qpkg.tar; do
	name=`cut -d' ' -f3 hb/$f.cksum`	# not always the name of the file
	(cd n/boot && cksum $f) | sed "s,[^ ]*\$,$name," > n/boot/$f.cksum
done
for f in bzImage initrd.boot qpkg.tar rootfs2.bz rootfs_ext.tgz; do
	printf '%-16s %10d  QTS %10d\n' $f `stat -c %s n/boot/$f` `stat -c %s hb/$f`
done
echo ok > img.ok
