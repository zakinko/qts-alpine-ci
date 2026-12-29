#!/bin/sh
#
# programs.sh: the musl and the servers that are made for QTS 5.2, into
# /w/programs
#
# In Alpine, called by ci/programs.sh.

set -eu
apk add -q autoconf automake bison build-base clang flex gettext-dev libtool \
    lld llvm meson ninja-is-really-ninja perl-parse-yapp pkgconf python3 \
    qemu-arm rpcgen
sh old/x31/build/packages.sh $W/ar dev > /dev/null
sh old/x31/build/musl.sh $W/ldmusl $W/ar
cp $W/ldmusl /w/programs/ldmusl
mkdir -p /w/programs/pk
for name in rpcbind-qts nfs-qts netatalk-qts musl-nscd \
    7zip-qts samba-qts; do
	if ! sh old/x31/build/aport.sh $name $W/ar /w/programs/pk/$name > $W/log 2>&1; then
		tail -n 40 $W/log
		exit 1
	fi
done
