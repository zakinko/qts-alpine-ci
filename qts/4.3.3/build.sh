#!/bin/sh
#
# build.sh: what the VM starts from, into /w/vm
#
# In Alpine, by ci/alpine.sh.  Takes /w/fw of fetch.sh and /w/programs of
# ci/programs.sh.  All of it is of QNAP or has files of QNAP in it.  The scripts
# of old/419/build do it, in /o/419.
#
# vm/alpine and vm/official have the same files.
#
#	parts/		the files of an update

set -eu
W=/w
vm=$W/vm
o=$W/419

step()
{
	echo "== $(date +%T) $*"
}

# quiet COMMAND...: say only what went wrong
quiet()
{
	"$@" > $W/log 2>&1 || { tail -n 40 $W/log; exit 1; }
}

# firmware: the parts of the official one, where the scripts want them
firmware()
{
	fw=$o/fw
	mkdir -p $fw/i $fw/e $fw/ext $fw/qp $W/m
	read -r name _ < $W/firmware
	python3 -I build/unpack.py "$W/fw/$name.zip" $fw/x
	gunzip -c $fw/x/initrd.boot > $W/initrd.img
	mount -o loop,ro $W/initrd.img $W/m
	cp -a $W/m/. $fw/i/
	umount $W/m
	tar xzf $fw/x/rootfs_ext.tgz -C $fw/e
	mount -o loop,ro $fw/e/rootfs_ext.img $W/m
	cp -a $W/m/. $fw/ext/
	umount $W/m
	tar xf $fw/x/qpkg.tar -C $fw/qp
	unshare -m sh old/419/vm/tree.sh $W/initrd.img $o/t1
}

# glibc_modules: what is linked with the glibc of the firmware
glibc_modules()
{
	p=$W/programs
	cc="clang --target=armv5te-alpine-linux-musleabi --sysroot=$p/cc
	    -march=armv5te -mfloat-abi=soft -marm -fuse-ld=lld"
	mkdir -p $o/nssout
	CC=$cc NM=llvm-nm READELF=llvm-readelf LIBGCC=$p/cc/libgcc.a \
	SOCKDIR=/usr/local/samba/var/run/winbindd \
	    sh old/x86/nss/build.sh $p/samba-qts/src $o/t1/lib \
	    $o/nssout/libnss_winbind.so.2
	# shellcheck disable=SC2086
	$cc -std=gnu11 -Os -Wall -Wextra -Werror -ffreestanding -nostdlib \
	    -no-pie -fno-pic -fno-stack-protector \
	    -Wl,-dynamic-linker,/lib/ld-linux.so.3 -Wl,--hash-style=sysv \
	    -Wl,--allow-shlib-undefined -Wl,-z,defs old/x86/nss/ldap_pass.c \
	    $o/fw/ext/usr/lib/libuLinux_config.so.0.0 $o/t1/lib/libc.so.6 \
	    -o $o/nssout/ldap_pass
}

# parts KIND DIR: the files of an update for the VM
parts()
{
	mkdir -p "$vm/$1/parts"
	for f in uImage initrd.boot rootfs2.img rootfs_ext.tgz qpkg.tar; do
		cp "$2/$f" "$vm/$1/parts/"
		(cd "$vm/$1/parts" && cksum $f > $f.cksum)
	done
}

apk upgrade -q
apk add -q bash binutils bzip2 ca-certificates-bundle clang coreutils e2fsprogs \
    e2fsprogs-extra findutils gzip lld llvm mount patchelf python3 \
    qemu-arm tar umount util-linux-misc xz
for i in 0 1 2 3 4 5 6 7; do
	[ -e /dev/loop$i ] || mknod /dev/loop$i b 7 $i
done
umask 022
mkdir -p $o /o
ln -s $o /o/419
sh ci/qts/binfmt.sh
cp -R $W/programs/pkgs $o/pkgs

step "open the firmware"
firmware

step "Alpine and the parts of the update"
glibc_modules
quiet sh old/419/build/all.sh $o/out

step "the VM"
parts alpine $o/out/parts
parts official $o/fw/x
chmod -R a+rwX $vm
rm -rf $o

step "done"
