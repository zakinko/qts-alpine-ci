#!/bin/sh
#
# programs.sh: the musl and the servers that are made for QTS 5.2, into
# /w/programs
#
# In Alpine, called by ci/programs.sh.

set -eu
apk add -q autoconf automake bison build-base clang flex gettext-dev libtool \
    lld llvm meson perl-parse-yapp pkgconf python3 \
    qemu-arm rpcgen
sh old/x31/build/packages.sh $W/ar dev > /dev/null
sh old/x31/build/musl.sh $W/ldmusl $W/ar
cp $W/ldmusl /w/programs/ldmusl
mkdir -p /w/programs/pk
# Try them all, so that one run shows everything that does not build.
failed=
for name in bash-qts tar-qts rpcbind-qts nfs-qts netatalk-qts musl-nscd \
    7zip-qts samba-qts; do
	echo "-- $(date +%T) $name"
	pk=/w/programs/pk/$name
	sh old/x31/build/aport.sh $name $W/ar $pk > $W/log 2>&1 && continue
	failed="$failed $name"
	find $pk.work -name config.log -exec grep -h 'error:' {} + | sort -u |
	    head -n 20 || :
	tail -n 40 $W/log
	rm -rf $pk.work
done
[ -z "$failed" ] || { echo "not made:$failed" >&2; exit 1; }
