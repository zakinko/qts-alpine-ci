#!/bin/sh
#
# build.sh: what the VM starts from, into /w/vm
#
# In Alpine, by ci/alpine.sh.  Takes /w/fw of fetch.sh and /w/programs of
# ci/programs.sh.  All of it is of QNAP or has files of QNAP in it.
#
# vm/alpine and vm/official have the same files.
#
#	bzImage, initrd		the kernel and the initrd, for the VM
#	dom.img			the boot disk, as an update leaves it
#	update.img		the file for the update
#	parts			the sums of what the update puts on the boot disk

set -eu
W=/w
vm=$W/vm
b=$PWD/old/x86/build
out=$W/programs/out
. ci/model/model

step()
{
	echo "== $(date +%T) $*"
}

# from_ext FILE: a file of rootfs_ext, on the standard output
from_ext()
{
	mkdir -p $W/ext
	tar xzf $W/x/rootfs_ext.tgz -C $W
	mount -o loop,ro $W/rootfs_ext.img $W/ext
	cat "$W/ext/$1"
	umount $W/ext
}

# field N: what the official file for the update says, 1 the model, 2 the
# version, 3 the number of the build
field()
{
	tail -c 64 $vm/official/update.img | tail -c +$((16 * $1 - 15)) |
	    head -c 16 | tr -d '\0'
}

# glibc_modules: what is linked with the glibc of the firmware
glibc_modules()
{
	sh old/x86/tools/a86.sh $W/sys alpine-base bison build-base flex \
	    linux-headers musl-nscd-dev > /dev/null
	src=$W/sys/src
	mkdir -p $src/musl-nscd $src/qts $src/samba $W/sys/out
	mount --bind /dev $W/sys/dev
	aports=https://raw.githubusercontent.com/alpinelinux/aports/3.25-stable
	wget -q -O $src/musl-nscd/APKBUILD $aports/main/musl-nscd/APKBUILD
	sed 's/^sha512sums="//' $src/musl-nscd/APKBUILD |
	    grep -E '^[0-9a-f]{128}  [^ ]*\.tar\.gz$' > $src/musl-nscd/sums
	f=$(awk '{ print $2 }' $src/musl-nscd/sums)
	wget -q -O "$src/musl-nscd/$f" \
	    "https://distfiles.alpinelinux.org/distfiles/v3.25/$f"
	(cd $src/musl-nscd && sha512sum -c sums > /dev/null)
	cp old/419/patches/musl-nscd/musl-nscd-eof.patch $src/musl-nscd/nscd-eof.patch
	cp old/x86/nss/ldap_pass.c old/439/tools/idhd.c $b/nscd.sh $src/
	cp -R old/x86/nss $out/samba-qts/src $src/samba/
	cp $W/off/r/usr/lib/libuLinux_config.so.0.0 $src/qts/
	cp -L $W/off/i/lib/libc.so.6 $W/off/i/lib/libpthread.so.0 \
	    $W/off/i/lib/ld-linux.so.2 $src/qts/
	cat > $src/all.sh <<-'X'
	set -e
	sh /src/nscd.sh
	LIBGCC=$(gcc -print-libgcc-file-name) \
	SOCKDIR=/usr/local/samba/var/run/winbindd \
	    sh /src/samba/nss/build.sh /src/samba/src /src/qts /out/libnss_winbind.so.2
	gcc -march=i486 -O2 -Wall -Wextra -shared -fPIC -nostdlib \
	    -fno-stack-protector -o /out/idhd.so /src/idhd.c
	X
	linux32 chroot $W/sys /bin/sh /src/all.sh > $W/log 2>&1 ||
	    { tail -n 40 $W/log; exit 1; }
	umount $W/sys/dev
}

# vm_files KIND PARTS: the files of a VM, from the parts of an update
vm_files()
{
	dir=$vm/$1 parts=$2 boot=$W/boot.$1
	mkdir -p $dir $boot
	kernel $parts/bzImage $dir/bzImage
	sh ci/qts/vminitrd.sh $parts/initrd.boot $dir/initrd $W/sys/out/idhd.so
	for f in bzImage initrd.boot rootfs2.bz rootfs_ext.tgz; do
		ln $parts/$f $parts/$f.cksum $boot/
	done
	cat $boot/*.cksum > $dir/parts
	# shellcheck disable=SC2086
	python3 -I ci/qts/dom.py $dir/dom.img $dom $boot
}

apk upgrade -q
apk add -q bash bzip2 coreutils e2fsprogs findutils gzip pigz python3 tar \
    unzip util-linux-misc mount umount xz
for i in 0 1 2 3 4 5 6 7; do
	[ -e /dev/loop$i ] || mknod /dev/loop$i b 7 $i
done
umask 022
mkdir -p $vm/alpine $vm/official $W/off/i $W/off/r $W/ird

step "open the firmware"
read -r name _ < $W/firmware
python3 -I build/unpack.py $W/fw/$name.zip $W/x
unzip -p $W/fw/$name.zip '*.img' > $vm/official/update.img
gzip -dc $W/x/initrd.boot > $W/ird.img
mount -o loop,ro -t ext2 $W/ird.img $W/ird
cp -a $W/ird/. $W/off/i/
umount $W/ird
tar xpjf $W/x/rootfs2.bz -C $W/off/r

step "Alpine"
# shellcheck disable=SC2046
sh old/x86/tools/a86.sh $W/alp $(sh ci/qts/packages.sh) > /dev/null
cat > $W/php <<E
#!/bin/sh
exec $W/alp/lib/ld-musl-i386.so.1 --library-path $W/alp/lib:$W/alp/usr/lib \
    $W/alp/usr/bin/php83 -d extension_dir=$W/alp/usr/lib/php83/modules "\$@"
E
chmod 755 $W/php
glibc_modules
cp -a $out $W/own
cp -a $W/sys/out/nscd $W/own/

step "tree"
t=$W/t
sh $b/mkroot.sh $W/off $W/alp $W/own $t > /dev/null
python3 -I $b/webconf.py $t/i
python3 -I $b/smbedit.py $t/i
sh $b/ftpd.sh $out/proftpd-qts/usr/local/sbin/proftpd $W/alp $t
mkdir $W/apache $W/samba $W/p
in_qpkg=yes
tar xf $W/x/qpkg.tar -O apache_php5.tgz > $W/apache.tgz 2> /dev/null ||
    { in_qpkg=; from_ext opt/source/apache_php5.tgz > $W/apache.tgz; }
tar xzf $W/apache.tgz -C $W/apache
sh $b/web.sh $W/apache/apache $W/alp $out/apache2-qts/usr/local/apache $t \
    $W/web.tgz > /dev/null
tar xf $W/x/qpkg.tar -O samba4.tgz | tar xzf - -C $W/samba
sh $b/samba.sh $W/samba/samba $W/alp $out/samba-qts/usr/local/samba \
    $W/sys/out/libnss_winbind.so.2 $t $W/samba4.tgz > /dev/null
sh $b/phpfix.sh $W/php $t/r

step "the parts of the update"
p=$W/p
if [ -n "$in_qpkg" ]; then
	sh $b/pack.sh $t $W/x $p
	WEB=$W/web.tgz sh $b/mkqpkg.sh $W/x/qpkg.tar $W/php $W/samba4.tgz $p/qpkg.tar
else
	sh $b/mkext.sh $W/x/rootfs_ext.tgz $W/web.tgz $W/ext.tgz
	EXT=$W/ext.tgz sh $b/pack.sh $t $W/x $p
	sh $b/mkqpkg.sh $W/x/qpkg.tar $W/php $W/samba4.tgz $p/qpkg.tar
fi
# the script that writes the boot disk, and the OpenSSL that it runs with
for f in boot config update fw_info update_img.sh libssl.so.1.0.0 libcrypto.so.1.0.0; do
	cp -a $W/x/$f $p/
done
sh $b/mkupd.sh $W/off/i "$(field 1)" "$(field 2)" "$(field 3)" $p \
    $vm/alpine/update.img

step "the VM"
vm_files alpine $p
vm_files official $W/x
chmod -R a+rwX $vm

step "done"
