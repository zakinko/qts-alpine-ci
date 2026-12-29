#!/bin/sh
# mkird.sh out
# The root of the flash (initrd.boot) with the base of Alpine: the original
# image is copied and changed in place, which keeps owners, modes and /dev.
# Run it in a mount namespace of its own: unshare -m sh mkird.sh out
#
# Only what works before the disk is mounted is here.  The rest is in
# rootfs_ext (mkext.sh), and links in /alp lead there, so that every program has
# the path that it has on x86.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$1
AR=/o/419/aroot
t=/o/419/m1
. "$here/lib.sh"

mount --make-rprivate /
gunzip -c /o/419/fw/x/initrd.boot > "$out"
mkdir -p "$t"
mount -o loop "$out" "$t"

# gone first, to make room in the image
rm -f "$t/bin/tar" "$t/bin/bzip2" "$t/bin/sh"
: > "$t/bin/tar"; : > "$t/bin/bzip2"; : > "$t/bin/sh"

take bin/busybox bin/bash bin/tar bin/coreutils
cp "$AR/alp/bin/pidof" "$t/alp/bin/"
cp "$AR/lib/ld-musl-arm.so.1" "$t/lib/"
mkdir -p "$t/alp/lib"
rm -f "$t"/alp/lib/libc.musl-*
ln -s /lib/ld-musl-arm.so.1 "$t/alp/lib/libc.musl-armel.so.1"
# samba の library は、cross の configure が rpath を確かめられず RUNPATH を
# 持たない。名前は他と重ならないので、最後に探させる。
smb=/usr/local/samba/lib
echo "/alp/lib:/alp/usr/lib:/mnt/ext/alp/lib:/mnt/ext/alp/usr/lib:$smb:$smb/private" \
    > "$t/etc/ld-musl-arm.path"
for d in etc usr/bin usr/sbin usr/lib/ssh usr/lib/netatalk usr/lib/libnfsidmap \
    usr/local; do
	ln -s "/mnt/ext/alp/$d" "$t/alp/$d"
done

# the programs of Alpine keep their pid files, locks and sockets in /run
ln -s var/run "$t/run"

link /alp/bin/bash bin/sh
link /alp/bin/tar bin/tar
link /alp/bin/coreutils bin/cat bin/cp bin/date usr/bin/id usr/bin/split
applets bin '[' awk bzcat bzip2 chgrp chmod chown cut dmesg echo egrep \
    false fgrep grep gunzip gzip kill ln ls md5sum mkdir mknod mktemp more mv \
    pwd renice rm rmdir sed setsid sha1sum sleep sync touch tr true tty umount \
    uname uniq usleep zcat
usr_applets
# daemon_mgr asks it all the time.  The one of busybox matches too much: see
# old/x86/pidof/pidof.c.
link /alp/bin/pidof bin/pidof sbin/pidof

sh "$here/../../wrappers/install.sh" /alp/bin "$t/alp/bin" ps mount poweroff dd
ln -s poweroff "$t/alp/bin/reboot"
ln -s poweroff "$t/alp/bin/halt"
link /alp/bin/ps bin/ps
link /alp/bin/mount bin/mount
link /alp/bin/dd bin/dd
for n in poweroff reboot halt; do link /alp/bin/$n sbin/$n; done
# on the disk, as in rootfs_ext
link /alp/usr/bin/fetch usr/bin/wget

# /etc/ssh had one key pair for every NAS in the world.  login.sh makes new
# ones in /etc/config/ssh.
rm -f "$t"/etc/ssh/ssh_host_*
# The same for HTTPS: own_cert.sh makes one for this NAS.
( cd "$t/etc/default_config/stunnel" &&
    rm backup.cert backup.key stunnel.pem stunnel.pem.temp )
install -m 755 "$here/../../x86/files/own_cert.sh" "$t/etc/init.d/"
python3 -I "$here/edit.py" "$t"
python3 -I "$here/webconf.py" "$t"
for s in login.sh update_img.sh mountall Qthttpd.sh; do bash -n "$t/etc/init.d/$s"; done

# Without a disk, mountall unpacks rootfs2 into this root as well, 8.3 MB, and a
# file that does not fit is cut short.  The room is in the file system itself:
# the original has 8720 inodes, of which 3400 are used, and 400 KB for a resize
# that never comes.
e2=$(mktemp)
truncate -s "$(stat -c %s "$out")" "$e2"
mke2fs -q -F -t ext2 -b 1024 -m 0 -N 4400 -O none,ext_attr,dir_index,filetype,sparse_super \
    -d "$t" "$e2"
umount "$t"
cat "$e2" > "$out"
rm -f "$e2"
e2fsck -fp "$out" || [ $? -le 1 ]
free=$(dumpe2fs -h "$out" 2>/dev/null | sed -n 's/^Free blocks: *//p')
echo "$out: $free KB free"
[ "$free" -ge 9000 ] || { echo "too little for rootfs2" >&2; exit 1; }
