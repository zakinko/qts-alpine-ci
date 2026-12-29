#!/bin/sh
# pack.sh image out
# Compress the root for the flash.  The kernel of QTS unpacks xz (CRC32 only,
# lib/xz in the kernel), and RootFS1 is 9437184 bytes.
set -eu
xz --format=xz --check=crc32 --lzma2=preset=9e,dict=8MiB -T1 -c "$1" > "$2"
size=$(stat -c %s "$2")
echo "$2 $size, $((9437184 - size)) left"
[ "$size" -le 9437184 ]
