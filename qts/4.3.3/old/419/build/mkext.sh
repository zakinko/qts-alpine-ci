#!/bin/sh
# mkext.sh out [stage]
# rootfs_ext, the part of the system that QTS keeps on the disk, with the
# programs of Alpine.  Run it as mkird.sh.  stage is what mkweb.sh and mksamba.sh
# left: the libraries of the packages.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$1 stage=${2:-}
AR=/o/419/aroot
t=/o/419/m3
. "$here/lib.sh"

mount --make-rprivate /
# QTS leaves 3 MB free, and two sets of libraries take more.  The image cannot
# grow: 384 MiB into md13 is the mark that the disk belongs to this model.  So
# the file system is made again, with a journal of 4 MB and not 16, and with a
# third of the inodes (8000 are used).
truncate -s 401604608 "$out"
mke2fs -q -F -t ext3 -b 4096 -I 128 -N 32768 -m 0 -J size=4 \
    -O none,has_journal,ext_attr,dir_index,filetype,sparse_super,large_file \
    "$out"
mkdir -p "$t" "$t.old"
mount -o loop,ro /o/419/fw/e/rootfs_ext.img "$t.old"
mount -o loop "$out" "$t"
cp -a "$t.old/." "$t/"
umount "$t.old"

take usr/bin/openssl usr/bin/getfacl usr/bin/setfacl usr/bin/lsof
cp -a "$AR/alp" "$t/"
rm -f "$t"/alp/lib/libc.musl-* "$t/alp/usr/lib/ssh/ssh-keysign" \
    "$t"/alp/usr/bin/ssh-add "$t"/alp/usr/bin/ssh-agent "$t"/alp/usr/bin/ssh-keyscan
# the libraries of OpenSSH
for n in libcrypto.so.3 libz.so.1; do take usr/lib/$n; done
take usr/bin/curl usr/bin/wget usr/bin/rsync usr/bin/stunnel usr/sbin/ethtool usr/sbin/nscd
take usr/bin/zip usr/bin/unzip usr/bin/screen usr/bin/inotifywait \
    usr/bin/getfattr usr/bin/setfattr
take usr/sbin/afpd usr/sbin/cnid_metad usr/sbin/cnid_dbd usr/bin/dbd \
    usr/lib/netatalk/uams_dhx2_passwd.so usr/lib/netatalk/uams_guest.so
take usr/sbin/rpcbind usr/sbin/rpc.mountd usr/sbin/rpc.nfsd usr/sbin/rpc.statd \
    usr/sbin/rpc.idmapd usr/sbin/exportfs usr/sbin/sm-notify \
    usr/sbin/avahi-daemon usr/local/sbin/proftpd
# idmapd loads this one by its name
install -D "$AR/alp/usr/lib/libnfsidmap/nsswitch.so" \
    "$t/alp/usr/lib/libnfsidmap/nsswitch.so"
# LDAP: nscd loads the module by its name; ldap_pass is a program of glibc
take usr/sbin/nslcd usr/lib/libnss_ldap.so.2
install -m 755 "$here/../../x86/nss/nslcd-qts" "$t/alp/usr/sbin/"
install -m 755 /o/419/nssout/ldap_pass "$t/alp/usr/bin/"
[ -z "$stage" ] || cp -a "$stage/alp" "$t/"
mkdir -p "$t/alp/etc"
cp "$AR/etc/ssl/certs/ca-certificates.crt" "$t/alp/etc/"

usr_applets
link /alp/bin/coreutils usr/bin/cp usr/bin/id usr/bin/split usr/bin/du
A=/alp/usr
link $A/bin/ssh usr/bin/ssh
link $A/bin/ssh-keygen usr/bin/ssh-keygen
link $A/bin/scp usr/bin/scp usr/sbin/scp
link $A/sbin/sshd usr/sbin/sshd
link $A/lib/ssh/sftp-server usr/libexec/sftp-server
link $A/bin/getfacl usr/bin/getfacl
link $A/bin/setfacl usr/bin/setfacl
link $A/bin/getfattr usr/bin/getfattr
link $A/bin/setfattr usr/bin/setfattr
link $A/bin/lsof usr/sbin/lsof
link $A/bin/screen usr/sbin/screen
link $A/bin/inotifywait usr/sbin/inotifywait
link $A/bin/zip usr/local/sbin/zip
link $A/bin/unzip usr/bin/unzip usr/local/sbin/unzip

# NFS and Bonjour.  rpc.rquotad (the quota of QTS) and rpc.svcgssd (Kerberos) stay
link $A/sbin/rpcbind usr/bin/portmap
for n in rpc.mountd rpc.nfsd rpc.statd rpc.idmapd exportfs sm-notify; do
	link $A/sbin/$n usr/sbin/$n
done
rm "$t/usr/sbin/mDNSResponderPosix"
install -m 755 "$here/../../x86/wrappers/mDNSResponderPosix" "$t/usr/sbin/"

# mod_qts of ours does what QTS had libtrash.so (glibc) and its own code for
link /alp/usr/local/sbin/proftpd usr/local/sbin/proftpd

# AFP.  mkafpconf names uams_dhx2_pam; the password in the clear and the key
# exchange of 128 bits are gone.
for n in afpd cnid_metad cnid_dbd; do link $A/sbin/$n usr/local/sbin/$n; done
# where cnid_metad looks for it
ln -s /alp/usr/sbin/cnid_dbd "$t/usr/sbin/cnid_dbd"
link $A/bin/dbd usr/local/sbin/dbd
rm "$t"/usr/local/etc/netatalk/uams/*
ln -s $A/lib/netatalk/uams_dhx2_passwd.so \
    "$t/usr/local/etc/netatalk/uams/uams_dhx2_pam.so"
ln -s $A/lib/netatalk/uams_guest.so "$t/usr/local/etc/netatalk/uams/"

mv "$t/alp/usr/bin/openssl" "$t/alp/usr/bin/openssl.bin"
sh "$here/../../wrappers/install.sh" $A/bin "$t/alp/usr/bin" openssl
link $A/bin/openssl usr/bin/openssl

# wget and curl read the proxy of QTS.  rsync keeps the one of QNAP beside it for
# the calls that only that one knows.
w=$here/../../x86/wrappers
install -m 755 "$w/fetch" "$t/alp/usr/bin/fetch"
install -m 755 "$w/rsync" "$t/alp/usr/bin/rsync-qts"
link $A/bin/fetch usr/local/sbin/curl usr/bin/wget
mv "$t/usr/bin/rsync" "$t/usr/bin/rsync.qnap"
ln -s $A/bin/rsync-qts "$t/usr/bin/rsync"
link $A/bin/stunnel usr/sbin/stunnel

# installtgz.sh puts ours here
rm -f "$t"/usr/lib/libnss_win*

# $s{0} is an error in PHP 8, and this is the only one in QTS 4.3.3
f=$t/usr/local/amazons3/amazonS3RR.php
[ "$(grep -c '\$value{0}' "$f")" -eq 1 ]
sed -i 's/\$value{0}/$value[0]/' "$f"

df -k "$t" | tail -1
umount "$t"
e2fsck -fp "$out" || [ $? -le 1 ]
