#!/bin/sh
#
# programs.sh: what is built from source, into /w/programs
#
# In Alpine, by ci/alpine.sh.  First musl and gcompat, which every QTS gets, and
# then what ci/qts/programs.sh adds for its version.  Nothing of QNAP goes in, so
# the result may be kept in a cache.

set -eu
apk upgrade -q
apk add -q argp-standalone build-base git libucontext-dev linux-headers \
    musl-obstack-dev patch tar xz
sh ci/wgetrc.sh
export W=/w/tmp
mkdir -p $W /w/programs
echo "== musl and gcompat"
sh build/libs.sh
cp $W/ldmusl.new $W/new3.so /w/programs/
[ ! -f ci/qts/programs.sh ] || sh ci/qts/programs.sh
rm -rf $W
