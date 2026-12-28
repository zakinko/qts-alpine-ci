#!/bin/sh
#
# programs.sh: what is built from source, into /w/programs
#
# In Alpine, by ci/alpine.sh.  Nothing of QNAP goes in, so the result may be
# kept in a cache.

set -eu
apk upgrade -q
apk add -q argp-standalone bash build-base git libucontext-dev linux-headers \
    musl-obstack-dev patch patchelf python3 tar wget xz
# a server that is busy is asked again; the wget of busybox does not do that
printf 'tries = 6\nwaitretry = 20\nretry_on_http_error = 429,500,502,503,504\n' >> /etc/wgetrc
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
