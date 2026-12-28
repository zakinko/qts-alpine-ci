#!/bin/sh
#
# programs.sh: what is built from source, into /w/programs
#
# In Alpine, by ci/alpine.sh.  Nothing of QNAP goes in, so the result may be
# kept in a cache.

set -eu
apk upgrade -q
apk add -q argp-standalone bash build-base git libucontext-dev linux-headers \
    musl-obstack-dev patch patchelf python3 tar xz
export W=/w/tmp
mkdir -p $W /w/programs
echo "== musl and gcompat"
sh build/libs.sh
echo "== 7z"
sh build/7z.sh
echo "== Samba"
WORK=$W/samba sh samba/src/build.sh /w/programs/samba \
    trashat nscd streams_depot
cp $W/ldmusl.new $W/new3.so $W/7zs/7z /w/programs/
rm -rf $W
