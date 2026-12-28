#!/bin/sh
#
# programs.sh: what QTS 6.1 needs besides musl and gcompat
#
# Called by ci/programs.sh.

set -eu
apk add -q bash patchelf python3
echo "== 7z"
sh build/7z.sh
cp "$W/7zs/7z" /w/programs/
echo "== Samba"
WORK=$W/samba sh samba/src/build.sh /w/programs/samba \
    trashat nscd streams_depot
