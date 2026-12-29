#!/bin/sh
# tree.sh W
# QTS 5.2 for the NASes of 1 GB on the base of Alpine.  W has
#
#	ird/	the initramfs of the firmware, with its device nodes
#	r2/	rootfs2.tgz of the firmware
#	ext/	the files of rootfs_ext of the firmware
#	ar/	an Alpine for armv7 with the packages of packages.sh
#	pk/	what aport.sh made: nfs-qts, rpcbind-qts, netatalk-qts,
#		musl-nscd, 7zip-qts, samba-qts, bash-qts, tar-qts
#	smb4/	samba4.tbz of the firmware
#	ldmusl	of musl.sh
#
# and gets
#
#	n/ird.cpio	the new initramfs, for kimage.py
#	n/rootfs_ext.img	the new rootfs_ext
#	n/samba4.tbz		for qpkg.tar
#
# The firmware unpacks rootfs2.tgz, 153 MB, into RAM and leaves it there.  But
# mountall of these models still has the way of the older ones: when rootfs_ext
# has home/ and usr/, it deletes both from RAM and links to those on the disk.
# files/alp_ext.sh puts them there.  rootfs2.tgz stays as it is: it is for the
# first setup too, when there is no disk yet, and has the signature of QNAP.
#
# Alpine is at /alp in RAM and at /mnt/ext/alp on the disk.  The closed programs
# keep their glibc.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
W=$1
old=$here/../..
ld=ld-musl-armhf.so.1
cd "$W"
rm -rf n
mkdir n
cp -a ird n/ird
cp -a ext n/ext
for p in bash-qts tar-qts nfs-qts rpcbind-qts netatalk-qts musl-nscd 7zip-qts samba-qts; do cp -a "pk/$p/." ar/; done

# take TREE PATH...: programs and their libraries into TREE/alp
take()
{
	python3 -I "$old/x86/build/take.py" "$W/ar" "$@"
}

# there TREE PATH: it has to be in QTS
there()
{
	[ -e "$1$2" ] || [ -L "$1$2" ] || { echo "not in QTS: $2" >&2; exit 1; }
}

# link ram|disk TARGET PATH...: at once in the initramfs, and later by
# files/alp_ext.sh on the disk
link()
{
	on=$1 to=$2
	shift 2
	for p; do
		if [ "$on" = ram ]; then
			there n/ird "$p"
			rm -f "n/ird$p"
			ln -s "$to" "n/ird$p"
		else
			there r2 "$p"
			change link "$to" "$p"
		fi
	done
}

change()
{
	echo "$*" >> n/ext/alp/changes
}

mkdir -p n/ext/alp
take n/ird bin/busybox
mkdir -p n/ird/alp/lib
install -m 755 ldmusl n/ird/lib/$ld
rm -f n/ird/alp/lib/libc.musl-*
ln -s /lib/$ld n/ird/alp/lib/libc.musl-armv7.so.1
echo /alp/lib:/alp/usr/lib:/mnt/ext/alp/lib:/mnt/ext/alp/usr/lib \
    > n/ird/etc/ld-musl-armhf.path

grep -v '^#' "$here/programs" | while read -r where from paths; do
	case $where in
	ram)	root=n/ird at=/alp;;
	disk)	root=n/ext at=/mnt/ext/alp;;
	esac
	if [ "$from" = applet ]; then
		for p in $paths; do
			sh "$here/applet" "$W" "${p##*/}"
		done
		link $where /alp/bin/busybox $paths
		continue
	fi
	take $root "$from"
	link $where "$at/$from" $paths
done

# The wrappers name the programs as /alp/usr/bin/...; that is on the disk.
for d in usr/sbin; do
	ln -s /mnt/ext/alp/$d n/ird/alp/$d
done
mkdir -p n/ird/alp/usr/bin n/ext/alp/etc n/ext/alp/usr/bin
cp ar/etc/ssl/certs/ca-certificates.crt n/ext/alp/etc/
ln -s /mnt/ext/alp/etc n/ird/alp/etc

take n/ext usr/bin/rsync usr/bin/wget
for p in rsync wget; do
	ln -s /mnt/ext/alp/usr/bin/$p n/ird/alp/usr/bin/$p
done
install -m 755 "$old/x86/wrappers/fetch" n/ext/alp/usr/bin/fetch
ln -s fetch n/ext/alp/usr/bin/wget-qts
install -m 755 "$old/x86/wrappers/rsync" n/ext/alp/usr/bin/rsync-qts
there r2 /usr/bin/rsync
change move /usr/bin/rsync /usr/bin/rsync.qnap
change link /mnt/ext/alp/usr/bin/rsync-qts /usr/bin/rsync
link disk /mnt/ext/alp/usr/bin/fetch /usr/bin/wget

# File Station gives 7z two switches of QNAP
take n/ext usr/bin/7zz
sed 's,^real=.*,real=/mnt/ext/alp/usr/bin/7zz,' "$old/../wrappers/7z" \
    > n/ext/alp/usr/bin/7z
chmod 755 n/ext/alp/usr/bin/7z
link disk /mnt/ext/alp/usr/bin/7z /usr/local/sbin/7z
change remove /usr/local/sbin/7z.so

sh "$old/wrappers/install.sh" /alp/bin n/ird/alp/bin dd
link ram /alp/bin/dd /bin/dd

# NFS: rpc.idmapd loads this one by its name
mkdir -p n/ext/alp/usr/lib/libnfsidmap n/ird/alp/usr/lib
cp ar/alp/usr/lib/libnfsidmap/nsswitch.so n/ext/alp/usr/lib/libnfsidmap/
ln -s /mnt/ext/alp/usr/lib/libnfsidmap n/ird/alp/usr/lib/libnfsidmap

# AFP: mkafpconf names uams_dhx2_pam.  The password in the clear and the key
# exchange of 128 bits are gone.  cnid_metad looks for cnid_dbd in /usr/sbin.
take n/ext usr/lib/netatalk/uams_dhx2_passwd.so usr/lib/netatalk/uams_guest.so
u=/usr/local/etc/netatalk/uams
for p in r2$u/*; do change remove "${p#r2}"; done
change link /mnt/ext/alp/usr/lib/netatalk/uams_dhx2_passwd.so $u/uams_dhx2_pam.so
change link /mnt/ext/alp/usr/lib/netatalk/uams_guest.so $u/uams_guest.so
change link /mnt/ext/alp/usr/sbin/cnid_dbd /usr/sbin/cnid_dbd

# SMB.  The module for the programs of glibc is linked with the one of QTS.
mkdir -p nss
cc="${CLANG:-clang} --target=armv7-alpine-linux-musleabihf --sysroot=$W/ar -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=hard -fuse-ld=lld -Qunused-arguments"
CC="$cc -mthumb" \
LIBGCC=$(ls ar/usr/lib/gcc/*/*/libgcc.a | head -n 1) SOCKDIR=/usr/local/samba/var/run/winbindd \
    sh "$old/x86/nss/build.sh" ar/src "$W/ird/lib" "$W/nss/libnss_winbind.so.2"
sh "$here/samba.sh" "$W"
# samba4.tbz is the one package that is not signed
f=n/ird/etc/init.d/cs_fw_verify.sh
sed -i 's/^\(TGZ_LIST=".*\) samba4\.tbz /\1 /' $f
! grep -q '^TGZ_LIST=.*samba4' $f

# musl asks this one while the NAS is in a domain.  The wrappers and edit.py
# find it under /alp/usr/sbin, on the disk.
take n/ext usr/sbin/nscd

# With LDAP it asks nslcd, by a module that it loads by its name.  Only the
# library of QTS can read the password of the NAS for the server, so ldap_pass
# is a program of glibc.
take n/ext usr/sbin/nslcd usr/lib/libnss_ldap.so.2
install -m 755 "$old/x86/nss/nslcd-qts" n/ext/alp/usr/sbin/
$cc -marm -std=gnu11 -Os -Wall -Wextra -Werror -ffreestanding -nostdlib \
    -no-pie -fno-pic -fno-stack-protector \
    -Wl,-dynamic-linker,/lib/ld-linux-armhf.so.3 -Wl,--hash-style=sysv \
    -Wl,--allow-shlib-undefined "$old/x86/nss/ldap_pass.c" \
    r2/usr/lib/libuLinux_config.so.0.0 ird/lib/libc.so.6 \
    -o n/ext/alp/usr/bin/ldap_pass
ln -s /mnt/ext/alp/usr/bin/ldap_pass n/ird/alp/usr/bin/ldap_pass
python3 -I "$here/edit.py" n/ird
for f in nfs atalk.sh nsswitch.sh; do sh -n n/ird/etc/init.d/$f; done

# rootfs_ext is packed with xz, it has to fit into the flash
f=n/ird/etc/init.d/mountall
sed -i -e 's,/bin/tar xzf \(\${*[A-Z_]*}*[a-z_/.]*\) -O > ,/alp/bin/busybox unxz -c \1 | /bin/tar xf - -O > ,' \
    -e '/^	_mnt_result=/a\
	/etc/init.d/alp_ext.sh $MNT_POINT' $f
[ "$(grep -c 'unxz -c' $f)" -eq 4 ] && [ "$(grep -c alp_ext.sh $f)" -eq 1 ] ||
    { echo "mountall has changed" >&2; exit 1; }
install -m 755 "$here/../files/alp_ext.sh" n/ird/etc/init.d/

# /init copies the initramfs into a tmpfs with tar.  To set the mode of a
# directory, the tar of Alpine wants /proc; without it they all stay at 700.
f=n/ird/init
[ -d n/ird/proc ]
sed -i 's,^tar -cf - \. | \(tar -xf - .*\)$,mount -t proc proc /proc\
tar --one-file-system -cf - . | \1\
umount /proc,' $f
[ "$(grep -c '^tar --one-file-system' $f)" -eq 1 ] ||
    { echo "init has changed" >&2; exit 1; }

# the programs of Alpine keep their files in /run
[ -e n/ird/run ] || ln -s var/run n/ird/run

# Some packages carry a RUNPATH of /usr/lib, where QTS has libraries of glibc
# with the same names.  ld-musl-armhf.path says where to look.
find n/ird/alp n/ext/alp -type f | while read -r f; do
	readelf -d "$f" 2>/dev/null | grep -q 'R\(UN\)*PATH' || continue
	patchelf --remove-rpath "$f"
done

# what is in RAM may not need a library of the disk, and no library is missing
sh "$here/check.sh" n/ird n/ext

(cd n/ird && find . | LC_ALL=C sort | cpio -o -H newc --quiet) > n/ird.cpio

# as the one of the firmware, but with files; mountall writes it over md13
size=$(stat -c %s rext/rootfs_ext.img)
rm -f n/rootfs_ext.img
truncate -s "$size" n/rootfs_ext.img
mke2fs -q -F -t ext3 -b 4096 -I 256 -N 49152 -m 0 -J size=4 -d n/ext \
    -O none,has_journal,ext_attr,dir_index,filetype,sparse_super,large_file \
    n/rootfs_ext.img
e2fsck -fn n/rootfs_ext.img > /dev/null
dumpe2fs -h n/rootfs_ext.img 2>/dev/null | grep '^Free blocks'
du -sm n/ird n/ext
