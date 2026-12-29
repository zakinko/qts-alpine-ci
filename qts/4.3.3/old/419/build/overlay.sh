#!/bin/sh
# overlay.sh
# Put our APKBUILDs over those of aports, and make the small changes to others.
# Run it again after a change in aports/.  With names, only those are checked.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
M=/o/419/aports/main

X=$here/../../x86/patches

mkdir -p $M/samba-qts $M/openssh-qts $M/netatalk-qts $M/pidof-qts $M/nfs-qts \
    $M/proftpd-qts
for f in disable-compile-error-test.patch ldb-tests.patch musl_uintptr.patch \
    default-config.patch sys-types-h.patch; do
	cp $M/samba/$f $M/samba-qts/
done
for f in disable-forwarding-by-default.patch sshd-flavor.patch \
    disable-fzero-call-used-regs-used-on-ppc64le.patch; do
	cp $M/openssh/$f $M/openssh-qts/
done
for f in musl-getservbyport.patch musl-svcgssd-sysconf.patch \
    musl-stat64.patch include-unistd.patch; do
	cp $M/nfs-utils/$f $M/nfs-qts/
done
cp "$X"/../nfs/qts-shares.patch "$X"/../nfs/bind-mount-exports.patch $M/nfs-qts/
cp "$X"/../ftp/* $M/proftpd-qts/
cp "$X"/samba-*.patch $M/samba-qts/
cp "$X"/openssh-*.patch $M/openssh-qts/
cp "$X"/netatalk-qts.patch "$X"/../ntlm/qts_ntlm.h $M/netatalk-qts/
cp "$X"/../ntlm/qts_ntlm.h $M/proftpd-qts/
cp "$X"/../pidof/pidof.c $M/pidof-qts/
for d in "$here"/../aports/*/; do
	mkdir -p "$M/$(basename "$d")"
	cp "$d"* "$M/$(basename "$d")/"
done

# abuild lets main take packages only from main; netatalk-qts needs bstring
r=$M/.rootbld-repositories
grep -q community "$r" || echo '$mirror/$version/community' >> "$r"

# patched package patch...: put patches in front of those of an APKBUILD
patched()
{
	local pkg=$1 p n
	shift
	for p; do
		n=$(basename "$p")
		grep -q "$n" "$M/$pkg/APKBUILD" ||
		    sed -i "s,^source=\",&$n\n	," "$M/$pkg/APKBUILD"
		cp "$p" "$M/$pkg/"
	done
	chown -R 1000:1000 "$M/$pkg"
	/o/419/ch su b -c "cd /o/aports/main/$pkg && abuild checksum"
}
patched musl "$here"/../patches/musl/*.patch "$X/musl-qnap-syscall-numbers.patch"
patched tar "$X/tar-keep-directory-symlink.patch"
patched bash "$X/bash-qts-source-cwd.patch"
patched musl-nscd "$here"/../patches/musl-nscd/*.patch

# split package build host [dev]: say which of the makedepends run here and which
# are for the target.  Without it a cross build installs all of them for this
# machine only.  dev is what the -dev package needs, less than on x86.
split()
{
	local f=$M/$1/APKBUILD
	[ -f "$f" ] || f=$M/../community/$1/APKBUILD
	sed -i '/^# armel:/,/^depends_dev=/d' "$f"
	cat >> "$f" <<EOF
# armel: old/419/build/overlay.sh
makedepends_build="$2"
makedepends_host="$3"
makedepends="$2 $3"
depends_dev="${4:-}"
EOF
}
# option package from to: a change of one line of an APKBUILD
option()
{
	local f=$M/$1/APKBUILD
	grep -qF -- "${3%%\\\\*}" "$f" && return
	grep -q -- "$2" "$f" || { echo "$1: no $2" >&2; exit 1; }
	sed -i "s|$2|$3|" "$f"
}
# Without threads OpenSSL takes no locks, and Apache and Samba have threads.
# There is no libatomic here; the locks of its own do instead.
option openssl '\$optflags no-threads"' \
    '$optflags -DBROKEN_CLANG_ATOMICS -DUSE_ATOMIC_FALLBACKS"'
option openssl "^	perl ./Configure" \
    "	sed -i 's/ex_libs .*threads(\"-latomic\").*//' Configurations/10-main.conf\n	perl ./Configure"
split nettle m4 gmp-dev gmp-dev
split stunnel "" "openssl-dev linux-headers"
option ../community/stunnel --disable-fips \
    "--disable-fips --with-ssl=\$CBUILDROOT/usr"
split ethtool "" linux-headers
option ethtool --mandir=/usr/share/man "--disable-netlink --mandir=/usr/share/man"
split pcre2 "" zlib-dev zlib-dev
option pcre2 "--enable-pcre2test-libedit" "--disable-pcre2test-libedit"
option pcre2 '_enable_jit="--enable-jit"' '_enable_jit="--disable-jit"'
split libevent "" openssl-dev
split bstring "meson ninja" ""
option ../community/bstring enable-tests=true enable-tests=false
split keyutils file linux-headers
option keyutils "make -j1 " "make CC=\"\$CC\" -j1 "
split screen "autoconf automake ncurses" ncurses-dev
option screen --enable-telnet "--enable-telnet --disable-pam"
split libgcrypt texinfo libgpg-error-dev libgpg-error-dev
split libxml2 "" zlib-dev zlib-dev
option libxml2 --with-lzma --without-lzma
split musl-nscd "bison flex" ""
split nss-pam-ldapd "autoconf automake" "openldap-dev musl-nscd-dev"
option nss-pam-ldapd --with-pam-seclib-dir=/usr/lib/security --disable-pam
# their makefiles name cc themselves
for n in bzip2 zip unzip; do
	option $n "make -f" "make CC=\"\$CC\" -f"
done
option bzip2 "make all" "make CC=\"\$CC\" AR=\$CHOST-ar RANLIB=\$CHOST-ranlib all"
# what configure cannot ask when it does not run here; Alpine on x86 finds these
option bash "^	./configure" "	bash_cv_getcwd_malloc=yes bash_cv_unusable_rtsigs=no \\\\\\n	bash_cv_printf_a_format=yes bash_cv_wexitstatus_offset=8 \\\\\\n	./configure"
# Only bash uses readline and ncurses in the flash, and as libraries they take
# 600 KB there.  It takes the readline of its own, and the few parts of ncurses.
split bash "bison flex" "ncurses-dev ncurses-static musl-libintl"
option bash "--with-installed-readline" "--without-installed-readline"
option bash "^	# parallel build workarounds" \
    "	sed -i -e 's,^RL_INCLUDEDIR = .*,RL_INCLUDEDIR = .,' -e \"s,^TERMCAP_LIB = .*,TERMCAP_LIB = \$CBUILDROOT/usr/lib/libncursesw.a,\" Makefile builtins/Makefile"
# These two and coreutils are in the flash, and Thumb code takes 600 KB less there
# (ARMv5TE has it, and the kernel of QTS runs it: "thumb" in /proc/cpuinfo).
# GCC has no -fstack-clash-protection for it; none of the three is setuid.
option bash 'export CFLAGS="\$CFLAGS -DSYS' \
    'export CFLAGS="${CFLAGS/-fstack-clash-protection/} -mthumb -DSYS'
option busybox 'local _extra_cflags= ' \
    "local _extra_cflags='\"-mthumb -fno-stack-clash-protection\"' "
option busybox '_extra_cflags="\$(pkg-config --cflags --static libutmps)"' \
    "_extra_cflags='\"-mthumb -fno-stack-clash-protection \"'\"\$(pkg-config --cflags --static libutmps)\""
# libtool links again at install, with the libraries of the build machine
for n in pcre2 libevent; do
	option $n "^	make$" "	find . -name libtool -exec sed -i 's/need_relink=yes/need_relink=no/' {} +\n	make"
done
option libgcrypt "./configure " \
    "SYSROOT=\$CBUILDROOT ./configure --with-libgpg-error-prefix=\$CBUILDROOT/usr "
option libdaemon "./configure" "ac_cv_func_setpgrp_void=yes ./configure"
option inotify-tools "./configure " "./configure --build=\$CBUILD --host=\$CHOST "

[ $# -gt 0 ] || set -- $(ls "$here/../aports")
for n; do
	chown -R 1000:1000 "$M/$n"
	/o/419/ch su b -c "cd /o/aports/main/$n && abuild ${SUM:-fetch verify}" ||
	    { echo "$n: checksum differs" >&2; exit 1; }
done
