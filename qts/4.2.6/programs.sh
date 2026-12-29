#!/bin/sh
#
# programs.sh: the musl and the servers that are made for QTS 4.2.6, into
# /w/programs/out
#
# In Alpine, called by ci/programs.sh.  They are built in an Alpine for x86,
# which runs on this machine as it is.

set -eu
old=$PWD/old/x86
B=$W/bld
aports=https://raw.githubusercontent.com/alpinelinux/aports/3.25-stable
archives=https://distfiles.alpinelinux.org/distfiles/v3.25

# fetch DIR SECTION/APORT PATTERN...: files that an aport of Alpine has, with
# its sums
fetch()
{
	dir=$B/src/$1 aport=$2
	shift 2
	mkdir -p "$dir"
	wget -q -O "$dir/APKBUILD" $aports/$aport/APKBUILD
	sed 's/^sha512sums="//' "$dir/APKBUILD" > "$dir/all"
	: > "$dir/sums"
	for pattern; do
		grep -E "^[0-9a-f]{128}  $pattern\$" "$dir/all" >> "$dir/sums" ||
		    { echo "$aport has no $pattern" >&2; exit 1; }
	done
	while read -r _ f; do
		case $f in
		*.patch) wget -q -O "$dir/$f" $aports/$aport/$f ;;
		*) wget -q -O "$dir/$f" $archives/$f ;;
		esac
	done < "$dir/sums"
	(cd "$dir" && sha512sum -c sums > /dev/null)
}

# aport NAME FILE...: an aport of old/x86/aports, for aport.sh
aport()
{
	dir=$B/src/$1
	mkdir -p "$dir"
	cp "$old/aports/$1/APKBUILD" "$dir/"
	shift
	cp "$@" "$dir/"
}

# build NAME COMMAND...: try them all, so that one run shows everything that
# does not build
build()
{
	name=$1
	shift
	echo "-- $(date +%T) $name"
	linux32 chroot $B /bin/sh "$@" > $W/log 2>&1 && return
	failed="$failed $name"
	tail -n 60 $W/log
}

sh $old/tools/a86.sh $B alpine-base build-base linux-headers patch xz \
    acl-dev apr-dev apr-util-dev attr-dev autoconf automake bison \
    bsd-compat-headers bstring-dev db-dev expat-dev flex gettext-dev \
    gnutls-dev iniparser-dev libcap-dev libdaemon-dev libevent-dev \
    libgcrypt-dev libtirpc-dev libtool meson ncurses-dev openldap-dev \
    openssl-dev pcre2-dev perl perl-parse-yapp popt-dev python3 readline-dev \
    rpcgen sqlite-dev util-linux-dev zlib-dev > $W/log ||
    { tail -n 20 $W/log; exit 1; }
mount --bind /dev $B/dev
mount -t proc proc $B/proc
trap 'umount $B/dev $B/proc' EXIT

fetch musl main/musl '[^ ]*\.tar\.gz' '[^ ]*\.patch'
fetch . main/openssh '[^ ]*\.tar\.gz' '[^ ]*\.patch'
fetch . main/avahi 'v[^ ]*\.tar\.gz'
fetch . main/bash 'bash-[^ ]*\.tar\.gz' 'bash[0-9]*-[0-9]*'
fetch . main/nfs-utils '[^ ]*\.tar\.xz' '[^ ]*\.patch'
fetch . main/rpcbind '[^ ]*\.tar\.bz2'
fetch . community/netatalk '[^ ]*\.tar\.xz'
fetch . main/tar '[^ ]*\.tar\.xz' '[^ ]*\.patch'
fetch samba-qts main/samba '[^ ]*\.tar\.gz' '[^ ]*\.patch'
fetch proftpd-qts community/proftpd 'proftpd-[0-9][^ ]*\.tar\.gz'
fetch apache2-qts main/apache2 'httpd-[^ ]*\.tar\.bz2'

# the names that the scripts of old/x86/build look for
s=$B/src
mv $s/v*.tar.gz "$s/avahi-$(cd $s && echo v*.tar.gz | sed 's/^v//')"
[ -f $s/bash-5.3.tar.gz ] || mv $s/bash-5.3*.tar.gz $s/bash-5.3.tar.gz
cp $old/patches/musl-qnap-syscall-numbers.patch $s/musl/qnap-syscall-numbers.patch
cp old/419/patches/musl/nscd-socket-of-its-own.patch \
    old/419/patches/musl/getentropy-without-getrandom.patch $s/musl/
for p in rlimit-sandbox-on-linux qts-admin qts-connlog qts-binding; do
	cp $old/patches/openssh-$p.patch $s/$p.patch
done
cp $old/patches/bash-qts-source-cwd.patch $old/patches/netatalk-qts.patch \
    $old/patches/netatalk-qts-binding.patch \
    $old/patches/netatalk-reload-at-once.patch $old/files/qts_binding.h \
    old/419/aports/netatalk-qts/qts-4.3-home.patch \
    $old/patches/tar-keep-directory-symlink.patch $old/nfs/qts-shares.patch $old/nfs/bind-mount-exports.patch \
    $old/ntlm/qts_ntlm.h $old/pidof/pidof.c $s/
aport samba-qts $old/patches/samba-*.patch $old/files/qts_binding.h
aport proftpd-qts $old/ftp/* $old/ntlm/qts_ntlm.h $old/files/qts_binding.h
aport apache2-qts $old/web/proxy-not-a-header.patch \
    $old/web/qts-binding.patch $old/files/qts_binding.h
f=mod-auth-external-8253b3b514838d281ff1bdb5d10b3dd5c91fda29.tar.gz
wget -q -O $s/apache2-qts/$f \
    https://github.com/phokz/mod-auth-external/archive/${f#mod-auth-external-}
echo "d96a9e97fa94d00e991edffee83311b6c224a3c05c88470d64da6e72429ff5af26fc19cee6d05d0ec06bd6b70e06d6db4be8fbf700e71a7cb483bd11a1dfba85  $s/apache2-qts/$f" |
    sha512sum -c - > /dev/null

mkdir $B/build
cp $old/build/*.sh ci/qts/aport.sh $B/build/
failed=
for name in muslb ossh avahi bash mountd netatalk pidof rpcbind tar; do
	build $name /build/$name.sh
done
for name in proftpd-qts apache2-qts samba-qts; do
	build $name /build/aport.sh $name
done
[ -z "$failed" ] || { echo "not made:$failed" >&2; exit 1; }
mv $B/out /w/programs/out
