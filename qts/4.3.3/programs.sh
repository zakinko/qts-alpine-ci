#!/bin/sh
#
# programs.sh: the packages that are made for QTS 4.3.3, into /w/programs
#
# In Alpine, called by ci/programs.sh.  Alpine has nothing for ARMv5, so all of
# it is cross built from its aports, the compiler first.  The scripts of
# old/419/build do it, in /o/419.
#
#	pkgs/		a repository for apk
#	cc/		the headers and libgcc.a, to link with the glibc of the
#			firmware later
#	samba-qts/src	what old/x86/nss/build.sh takes from Samba

set -eu
apk add -q bash e2fsprogs qemu-arm
o=$W/419
mkdir -p $o /o
ln -s $o /o/419
sh ci/qts/binfmt.sh
J=$(nproc)
export J

echo "-- $(date +%T) the place for the build"
# GitLab of Alpine turns the runner away, and this is its mirror
git clone -q --depth 1 -b 3.25-stable https://github.com/alpinelinux/aports.git $o/aports
sh old/419/build/setup.sh > $W/log 2>&1 || { tail -n 60 $W/log; exit 1; }

: > $o/log/summary
tail -f $o/log/summary &
sh old/419/build/packages.sh
kill $!
failed=$(sed -n 's/^FAILED \([^ ]*\) .*/\1/p' $o/log/summary)
for name in $failed; do
	echo "-- $name"
	tail -n 40 "$o/log/${name##*/}"
done
[ -z "$failed" ] || { echo "not made:" $failed >&2; exit 1; }

# the build takes its sources away when it is done
$o/ch su b -c "cd /o/aports/main/samba-qts && abuild unpack prepare" \
    > $W/log 2>&1 || { tail -n 20 $W/log; exit 1; }
s=$(echo $o/aports/main/samba-qts/src/samba-[0-9]*/)
p=/w/programs
mkdir -p $p/samba-qts/src/lib/util $p/cc
cp -R "${s}nsswitch" $p/samba-qts/src/
cp "${s}lib/util/dlinklist.h" $p/samba-qts/src/lib/util/
# abuild takes them out of the sysroot after each package
apk extract -q --allow-untrusted --destination $p/cc \
    $o/pkgs/main/armel/musl-dev-[0-9]*.apk
[ -s $p/cc/usr/include/stdio.h ]
# gcc-armel, or gcc-pass2-armel, which has the same names, when it has none
for f in $o/pkgs/main/x86_64/gcc-*armel-[0-9]*.apk; do
	d=$W/gcc/${f##*/}
	mkdir -p "$d"
	apk extract -q --allow-untrusted --destination "$d" "$f"
	find "$d" -name libgcc.a -exec cp {} $p/cc/ \;
	[ ! -s $p/cc/libgcc.a ] || break
done
[ -s $p/cc/libgcc.a ]
for section in main community; do
	mkdir -p $p/pkgs/$section
	cp -R $o/pkgs/$section/armel $p/pkgs/$section/
	find $p/pkgs/$section \( -name '*-dev-[0-9]*' -o -name '*-doc-[0-9]*' \
	    -o -name '*-dbg-[0-9]*' \) -exec rm {} +
done
