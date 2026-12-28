#!/bin/sh
#
# tree.sh: the tree of QTS on musl, with the programs of Alpine, in $W/qb
#
# Run it as root on the Alpine whose programs go in, after libs.sh.  $W is /w
# unless it is set.  It takes hb/ (the files of the firmware, from unpack.py),
# ldmusl.new and new3.so out of $W, and leaves
#
#	qts/	the tree as it is in the firmware
#	qpk/	the packages of qpkg.tar
#	alp/	the Alpine that the programs come from
#	qb/	the new tree
#
# "programs" has the paths in QTS that change, and the package for each.

set -eu
set -o pipefail
top=$(cd "$(dirname "$0")/.." && pwd)
W=${W:-/w}
cd "$W"

die()
{
	echo "tree.sh: $*" >&2
	exit 1
}

unpack()
{
	rm -rf qts qpk
	mkdir qts qpk
	lzma -dc hb/initrd.boot | (cd qts && cpio -idm --quiet)
	lzma -dc hb/rootfs2.bz | tar xf - -C qts
	tar xf hb/qpkg.tar -C qpk
	[ -f qts/etc/init.d/rcS ] && [ -d qts/usr/local ] || die "not a tree of QTS"
}

# Everything that belongs to glibc goes, and one loader takes its place: it
# loads libgcompat for the programs of glibc.
musl()
{
	rm -rf qb
	cp -a qts qb
	# the links that QTS makes when it starts
	chroot qb /sbin/ldconfig > /dev/null 2>&1 || :
	cd qb
	rm -f etc/ld.so.cache
	for l in libc libm libdl libpthread librt libresolv libutil libnsl libanl \
	    libBrokenLocale libthread_db libnss_files libnss_dns libnss_compat \
	    libnss_db libnss_hesiod libc_malloc_debug libmemusage libpcprofile; do
		rm -f lib/$l.so lib/$l.so.[0-9]* lib/$l-[0-9]*.so
	done
	rm -f lib/ld-linux* lib/ld-2* lib/libmvec* lib/libgomp*
	for l in libstdc++ libgcc_s libmvec; do
		rm -f lib/$l* usr/lib/$l*
	done
	for p in ldconfig nscd getent locale localedef iconvconfig iconv sln ldd \
	    pldd zdump zic; do
		for d in bin sbin usr/bin usr/sbin usr/local/bin usr/local/sbin; do
			rm -f $d/$p
		done
	done
	cp /usr/bin/getent /usr/bin/iconv /usr/bin/ldd usr/bin/

	cp "$W/ldmusl.new" lib/ld-musl-x86_64.so.1
	ln -s ld-musl-x86_64.so.1 lib/libc.musl-x86_64.so.1
	ln -s ld-musl-x86_64.so.1 lib/ld-linux-x86-64.so.2
	cp "$W/new3.so" lib/libgcompat.so.0
	ln -s libgcompat.so.0 lib/libresolv.so.2
	for l in libucontext.so.1 libobstack.so.1 libstdc++.so.6 libgcc_s.so.1 \
	    libgomp.so.1; do
		cp -L "$(ls /lib/$l /usr/lib/$l 2>/dev/null | head -n 1)" lib/
	done
	gcc -O2 -Wall -Wextra -fPIC -shared -Wl,-soname,libmvec.so.1 \
	    -o lib/libmvec.so.1 "$top/build/mvec.c" -lm
	strip lib/libmvec.so.1
	printf '/lib\n/usr/lib\n/usr/local/lib\n' > etc/ld-musl-x86_64.path
	# these are in rootfs_ext, not in the initrd
	rm -f mnt/ext/opt/source/apache_php5.tgz mnt/ext/debug_flag \
	    mnt/ext/addon_flag
	cd ..
}

needed()
{
	readelf -d "$@" 2>/dev/null |
	    sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | sort -u
}

# program NAME: the file behind it in alp/
program()
{
	for d in bin sbin usr/bin usr/sbin; do
		[ -e "alp/$d/$1" ] || [ -L "alp/$d/$1" ] || continue
		echo "alp$(chroot alp /bin/busybox readlink -f "/$d/$1")"
		return
	done
	die "Alpine has no $1"
}

alpine()
{
	rm -rf alp
	mkdir -p alp/etc/apk qb/lib/alpine/bin qb/lib/alpine/lib
	cp -r /etc/apk/keys /etc/apk/repositories alp/etc/apk/
	apk add -q --root alp --initdb --no-cache --no-scripts busybox \
	    $(awk '{ print $2 }' "$top/build/programs" | sort -u)
	while read -r path package; do
		[ -e "qb$path" ] || [ -L "qb$path" ] || die "QTS has no $path"
		file=$(program "${path##*/}")
		name=${path##*/}
		[ "${file##*/}" != coreutils ] || name=coreutils
		[ "${file##*/}" != busybox ] || die "$path is of busybox"
		if [ ! -f "qb/lib/alpine/bin/$name" ]; then
			cp "$file" "qb/lib/alpine/bin/$name"
			patchelf --set-rpath /lib/alpine/lib "qb/lib/alpine/bin/$name"
		fi
		ln -sfn "/lib/alpine/bin/$name" "qb$path"
	done < "$top/build/programs"
	libraries
}

# what the programs need, and what that needs
libraries()
{
	more=x
	while [ -n "$more" ]; do
		more=
		for l in $(needed qb/lib/alpine/bin/* qb/lib/alpine/lib/*); do
			case $l in libc.musl*) continue;; esac
			[ ! -e "qb/lib/alpine/lib/$l" ] || continue
			f=$(find alp/lib alp/usr/lib -name "$l" | head -n 1)
			[ -n "$f" ] || die "no $l"
			cp -L "$f" "qb/lib/alpine/lib/$l"
			more=x
		done
	done
	for f in qb/lib/alpine/lib/*; do
		chmod 755 "$f"
		strip "$f"
		needed "$f" | grep -qv '^libc\.musl' || continue
		patchelf --set-rpath /lib/alpine/lib "$f"
	done
}

[ -s hb/initrd.boot ] && [ -s ldmusl.new ] && [ -s new3.so ] ||
    die "no hb/, ldmusl.new or new3.so in $W"
unpack
musl
alpine
sh "$top/build/wrap.sh" "$W/qb"
echo "$(ls qb/lib/alpine/bin | wc -l) programs, $(ls qb/lib/alpine/lib | wc -l) libraries"
