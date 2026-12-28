#!/bin/sh
#
# build.sh: the boot disk and the initrd for the VM, into /w/vm
#
# In Alpine, by ci/alpine.sh.  Takes /w/fw of fetch.sh and /w/programs of
# ci/programs.sh.  All of it is of QNAP or has files of QNAP in it.

set -eu
export W=/w
vm=$W/vm
. ci/model/model

step()
{
	echo "== $(date +%T) $*"
}

# The key is only for this run.
key()
{
	mkdir -p $W/key
	(umask 077; openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 30 \
	    -subj "/CN=VM test only" -keyout $W/key/key.pem \
	    -out $W/key/cert.pem 2>/dev/null)
}

# A root shell on the second serial port, for the tests.
shell()
{
	mkdir -p $W/ov/root $W/ov/etc/init.d
	cat > $W/ov/root/peek.sh <<-'E'
	#!/bin/sh
	while :; do /bin/sh < /dev/ttyS1 > /dev/ttyS1 2>&1; sleep 1; done
	E
	awk '{ print } NR == 1 { print "/root/peek.sh &" }' \
	    $W/qb/etc/init.d/rcS > $W/ov/etc/init.d/rcS
	chmod 755 $W/ov/root/peek.sh $W/ov/etc/init.d/rcS
	(cd $W/ov && find . | cpio -o -H newc --quiet | gzip -1) > $W/ov.gz
}

initrd()
{
	cp $W/out/initrd.boot $vm/initrd
	n=$(stat -c %s $vm/initrd)
	head -c $(((4 - n % 4) % 4)) /dev/zero >> $vm/initrd
	cat $W/ov.gz >> $vm/initrd
}

apk upgrade -q
apk add -q bash binutils build-base cpio curl dosfstools e2fsprogs e2fsprogs-extra grep \
    linux-headers libucontext mtools musl-obstack openssl patch patchelf python3 \
    sgdisk tar util-linux wget xz
sh ci/wgetrc.sh
umask 022
# samba/install.sh takes what ci/programs.sh has built from its own directory
cp -r /src $W/src
cp -r $W/programs/samba/. $W/src/samba/
cd $W/src
WORK=$W/pam sh samba/src/build.sh samba packages > /dev/null
rm -rf $W/pam
cp $W/programs/ldmusl.new $W/programs/new3.so $W/

step "open the firmware"
python3 -I build/unpack.py $W/fw/x53d.zip $W/hb
rm $W/fw/x53d.zip
board $W/board
step "tree"
sh build/tree.sh
sh build/compat.sh $W/qb $W/programs/7z
step "Samba"
sh build/samba.sh
sh samba/install.sh $W/qb $W/smb/samba
sh build/putback.sh $W/qb $W/smb/samba $W/qsmb/samba $W/qts
step "boot files"
sh build/mkimg.sh
step "finish"
sh build/extra.sh > /dev/null
key
sh build/finish.sh -k $W/key -t "$W/board/etc/$conf" $W/n/boot $W/out
step "disk"
sh build/mkdisk.sh $W/out emmc.gz
mkdir -p $vm
gunzip -c $W/emmc.gz > $vm/emmc.img
truncate -s 4G $vm/emmc.img
cp $W/out/bzImage $vm/bzImage
shell
initrd
step "done"
rm -rf $W/src $W/hb $W/qts $W/qb $W/qpk $W/alp $W/qsmb $W/smb $W/n $W/out \
    $W/key $W/ov $W/ov.gz $W/emmc.gz $W/board
chmod -R a+rwX $vm
