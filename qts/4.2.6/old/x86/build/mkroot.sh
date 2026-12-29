#!/bin/sh
# mkroot.sh OFFICIAL ALPINE OWN OUT: the trees of the initrd (OUT/i) and of rootfs2 (OUT/r)
#	OFFICIAL	i and r of QTS 4.2.6 as released, with owners and devices
#	ALPINE		tree of a86.sh with the packages in PKGS
#	OWN		what ossh.sh, netatalk.sh, avahi.sh, rpcbind.sh, pidof.sh, bash.sh, tar.sh, mountd.sh and
#			nscd.sh and muslb.sh installed: openssh/alp, netatalk/alp, avahi/alp, rpcbind/alp, pidof/pidof,
#			bash/bash, tar/tar, nfs/rpc.mountd, nscd/nscd, nscd/ldap_pass, musl/ld-musl-i386.so.1
# mkroot.sh packages: the list of packages
set -e
PKGS="alpine-baselayout busybox bash coreutils tar bzip2 xz gzip unzip rsync wget curl iproute2-minimal
	openssl stunnel ethtool lsof screen inotify-tools ca-certificates-bundle
	grep sed acl attr zip libjpeg-turbo-utils libqrencode-tools
	acl-libs bstring db iniparser libatomic libevent libgcrypt
	nfs-utils rpcbind radvd libdaemon expat libintl nss-pam-ldapd"
[ "$1" != packages ] || { echo $PKGS; exit; }
[ $# = 4 ] || { echo "usage: $0 OFFICIAL ALPINE OWN OUT" >&2; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); q=$1 a=$2 own=$3 o=$4

rm -rf "$o"; mkdir -p "$o"; cp -a "$q/i" "$q/r" "$o/"

# link NAME...: in the tree $t, the path of QTS becomes a link to the program of Alpine
link()
{
	to=$1; shift
	for p; do
		[ -e "$t/$p" ] || [ -L "$t/$p" ] || { echo "not in QTS: $p" >&2; exit 1; }
		rm -f "$t/$p"; ln -s "$to" "$t/$p"
	done
}

# The initrd: what is needed before rootfs2 is unpacked
t=$o/i
python3 -I "$h/take.py" "$a" "$t" bin/busybox bin/bash
install -m 755 "$own/bash/bash" "$t/alp/bin/bash"
mkdir -p "$t/alp/lib"
cp "$own/musl/ld-musl-i386.so.1" "$t/lib/"
ln -s /lib/ld-musl-i386.so.1 "$t/alp/lib/libc.musl-x86.so.1"
echo /alp/lib:/alp/usr/lib > "$t/etc/ld-musl-i386.path"
link /alp/bin/bash bin/sh
rm -f "$t"/etc/ssh/ssh_host_*
# the certificate of the web, whose key is in every firmware of QNAP
(cd "$t/etc/default_config/stunnel" && rm backup.cert backup.key stunnel.pem stunnel.pem.temp)
for s in own_cert nss_musl; do install -m 755 "$h/../files/$s.sh" "$t/etc/init.d/"; done

# The applets that behave the same. Not here: halt, reboot, poweroff, init (the shutdown of QTS),
# crond, crontab (its paths), login, passwd, adduser and the like (its files), ps, top, free, df
# (their output is read), insmod and the like, ifconfig, route, hwclock.
has=" $(chroot "$a" /bin/busybox --list | tr '\n' ' ') "
applets()
{
	dir=$1; shift
	for n; do
		case $has in *" $n "*) link /alp/bin/busybox "$dir/$n";; *) echo "no applet $n" >&2;; esac
	done
}
applets bin [ awk bzcat chgrp chmod chown cut dmesg echo egrep false fgrep gunzip gzip kill ln ls \
	md5sum mkdir mktemp more mv pwd renice rm rmdir sha1sum sleep sync touch tr true tty uname uniq usleep zcat
rm "$t/bin/dd"; sh "$h/../../wrappers/install.sh" /alp/bin "$t/bin" dd
# daemon_mgr runs it for every service again and again. The one of busybox matches too much: see pidof.c
install -m 755 "$own/pidof/pidof" "$t/alp/bin/pidof"
link /alp/bin/pidof bin/pidof sbin/pidof
# QTS runs these all the time, and on long lines the ones of busybox are ten times slower than GNU.
# Here they are busybox until rootfs2 puts the real ones in the same place.
for p in grep sed; do ln -s busybox "$t/alp/bin/$p"; link /alp/bin/$p bin/$p; done

# rootfs2
t=$o/r
python3 -I "$h/take.py" "$a" "$t" bin/coreutils bin/grep bin/sed bin/tar usr/bin/bzip2 usr/bin/rsync usr/bin/wget usr/bin/curl \
	sbin/ip usr/bin/openssl usr/bin/stunnel usr/sbin/ethtool usr/bin/lsof usr/bin/screen usr/bin/inotifywait \
	usr/bin/unzip usr/bin/getfacl usr/bin/setfacl usr/bin/getfattr usr/bin/setfattr usr/bin/zip \
	usr/bin/cjpeg usr/bin/djpeg usr/bin/jpegtran usr/bin/qrencode
# QTS makes /home and others links to the disk, and extracts archives over them: this tar follows them
cp "$own/tar/tar" "$t/alp/bin/tar"
cp -a "$own/openssh/alp" "$t/"
rm -rf "$t/alp/usr/share" "$t/alp/usr/lib/ssh/ssh-keysign" "$t/alp/usr/lib/ssh/ssh-pkcs11-helper" \
	"$t/alp/usr/lib/ssh/ssh-sk-helper" "$t"/alp/usr/bin/ssh-add "$t"/alp/usr/bin/ssh-agent "$t"/alp/usr/bin/ssh-keyscan; rm -f "$t/alp/lib/libc.musl-x86.so.1"
applets usr/bin basename bunzip2 bzcat clear cmp cut dirname env expr find head hexdump install readlink reset \
	sort strings tail tee test time wc which whoami xargs yes
link /alp/bin/coreutils usr/bin/cp usr/bin/du usr/bin/id usr/bin/split
link /alp/usr/bin/openssl usr/bin/openssl
link /alp/usr/bin/ssh usr/bin/ssh
link /alp/usr/bin/ssh-keygen usr/bin/ssh-keygen
link /alp/usr/bin/scp usr/sbin/scp
link /alp/usr/sbin/sshd usr/sbin/sshd
link /alp/usr/lib/ssh/sftp-server usr/libexec/sftp-server
link /alp/usr/bin/stunnel usr/sbin/stunnel
link /alp/usr/sbin/ethtool usr/sbin/ethtool
link /alp/usr/bin/lsof usr/sbin/lsof
link /alp/usr/bin/screen usr/sbin/screen
link /alp/usr/bin/inotifywait usr/sbin/inotifywait
for p in getfacl setfacl getfattr setfattr; do link /alp/usr/bin/$p usr/bin/$p; done
for p in zip unzip cjpeg djpeg jpegtran qrencode; do link /alp/usr/bin/$p usr/local/sbin/$p; done
# AFP. Left out: the clear text password, DHX with its key exchange of 128 bits (Mac OS X before 10.7),
# and Kerberos. DHX2 has the name that the afp.conf of QTS uses.
cp -a "$own/netatalk/alp" "$t/"
rm -rf "$t/alp/usr/include" "$t/alp/usr/share" "$t/alp/usr/lib/pkgconfig" "$t/alp/usr/lib/netatalk/uams_dhx_"* "$t/alp/usr/lib/netatalk/uams_dhx.so" \
	"$t/alp/usr/lib/netatalk/uams_passwd.so" "$t/alp/usr/lib/netatalk/uams_clrtxt.so" \
	"$t/alp/usr/lib/netatalk/uams_randnum.so" "$t/alp/usr/lib/netatalk/uams_srp.so" \
	"$t/alp/usr/bin/afppasswd" "$t/alp/usr/sbin/netatalk"
libs=$(python3 -I "$h/take.py" -n "$t/alp/usr/lib" "$a" \
	"$t"/alp/usr/sbin/afpd "$t"/alp/usr/sbin/cnid_* "$t"/alp/usr/bin/dbd "$t"/alp/usr/lib/libatalk.so \
	"$t"/alp/usr/lib/netatalk/*.so)
python3 -I "$h/take.py" "$a" "$t" $libs
for p in afpd cnid_metad cnid_dbd; do link /alp/usr/sbin/$p usr/local/sbin/$p; done
link /alp/usr/bin/dbd usr/local/sbin/dbd
rm "$t"/usr/local/etc/netatalk/uams/*
for p in dhx2_pam:dhx2_passwd guest:guest; do
	ln -s /alp/usr/lib/netatalk/uams_${p#*:}.so "$t/usr/local/etc/netatalk/uams/uams_${p%:*}.so"
done
# NFS. rpc.rquotad (quota) and rpc.svcgssd (Kerberos) stay
python3 -I "$h/take.py" "$a" "$t" sbin/rpc.statd usr/sbin/sm-notify usr/sbin/rpc.mountd usr/sbin/rpc.nfsd \
	usr/sbin/rpc.idmapd usr/sbin/exportfs usr/sbin/radvd usr/lib/libnfsidmap/nsswitch.so
cp "$own/rpcbind/alp/sbin/rpcbind" "$t/alp/sbin/rpcbind"
# The shares of QTS are /NAME for the clients of NFS, and that of Alpine knows only real paths
cp "$own/nfs/rpc.mountd" "$t/alp/usr/sbin/rpc.mountd"
link /alp/sbin/rpcbind usr/bin/portmap
link /alp/sbin/rpc.statd usr/sbin/rpc.statd
for p in rpc.mountd rpc.nfsd rpc.idmapd sm-notify exportfs radvd; do link /alp/usr/sbin/$p usr/sbin/$p; done
# /usr/lib/libnfsidmap holds the glibc plug-in, for rpc.svcgssd. Ours is in a directory whose name has
# the same length, so that it fits into the library.
mkdir -p "$t/alp/lib"; mv "$t/alp/usr/lib/libnfsidmap" "$t/alp/lib/libnfsidmap"
python3 -I - "$t/alp/usr/lib/libnfsidmap.so.1" <<'EOF'
import os, sys
p = os.path.realpath(sys.argv[1])
b = open(p, 'rb').read()
old, new = b'\0/usr/lib/libnfsidmap\0', b'\0/alp/lib/libnfsidmap\0'
if b.count(old) != 1 or len(old) != len(new):
    sys.exit(p + ': the plug-in directory is not where it was')
open(p, 'wb').write(b.replace(old, new))
EOF
# rpcbind and rpc.statd keep their files in /run
ln -s var/run "$o/i/run"
# The users of a domain and of LDAP, for the programs of musl: see nss_musl.sh. nscd finds its modules by their
# names, and that of winbindd comes with the package of Samba.
python3 -I "$h/take.py" "$a" "$t" usr/sbin/nslcd usr/lib/libnss_ldap.so.2
install -m 755 "$own/nscd/nscd" "$h/../nss/nslcd-qts" "$t/alp/usr/sbin/"
install -m 755 "$own/nscd/ldap_pass" "$t/alp/usr/bin/"
ln -s /usr/local/samba/lib/libnss_winbind.so.2 "$t/alp/usr/lib/libnss_winbind.so.2"
# Bonjour
for p in sbin/avahi-daemon lib/libavahi-common.so.3 lib/libavahi-core.so.7; do cp -L "$own/avahi/alp/usr/$p" "$t/alp/usr/$p"; done
libs=$(python3 -I "$h/take.py" -n "$t/alp/usr/lib" "$a" \
	"$t/alp/usr/sbin/avahi-daemon" "$t"/alp/usr/lib/libavahi-*.so.*)
python3 -I "$h/take.py" "$a" "$t" $libs
rm "$t/usr/sbin/mDNSResponderPosix"; cp "$h/../wrappers/mDNSResponderPosix" "$t/usr/sbin/"
chmod 755 "$t/usr/sbin/mDNSResponderPosix"
# gpg stays: the licence library of QTS checks that it is the one of QNAP
# /usr/bin/ip is a link to /bin/ip, which is in the initrd and stays
mv "$t/usr/bin/rsync" "$t/usr/bin/rsync.qnap"; cp "$h/../wrappers/rsync" "$t/usr/bin/rsync"
rm -f "$t/usr/bin/rsyncd"; ln -s rsync.qnap "$t/usr/bin/rsyncd"
rm "$t/usr/bin/wget" "$o/i/sbin/curl"; mkdir -p "$t/sbin"
cp "$h/../wrappers/fetch" "$t/usr/bin/wget"; cp "$h/../wrappers/fetch" "$t/sbin/curl"
chmod 755 "$t/usr/bin/rsync" "$t/usr/bin/wget" "$t/sbin/curl"
mkdir -p "$t/alp/etc"; cp "$a/etc/ssl/certs/ca-certificates.crt" "$t/alp/etc/"

python3 -I "$h/edit.py" "$o/i"
for s in login.sh mountall stunnel.sh ftp.sh ldap_server.sh own_cert.sh nss_musl.sh winbind ldap.sh radvd.sh installtgz.sh atalk.sh; do chroot "$o/i" /alp/bin/bash -n "/etc/init.d/$s"; done
# a module that dlopen() cannot load is only a line in a log: DHX2 of AFP was without its libgcrypt
python3 -I "$h/take.py" -c "$o/i/alp" "$o/r/alp"
du -sk "$o/i" "$o/r" "$o/i/alp" "$o/r/alp"
