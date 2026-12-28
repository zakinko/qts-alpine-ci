#!/bin/sh
#
# open.sh: open the official firmware and compare it with its sums
#
# In Alpine, by ci/alpine.sh, after fetch.sh.  This is all there is for a QTS
# that has no build.sh yet.

set -eu
apk add -q python3 tar xz
while read -r name rest; do
	python3 -I build/unpack.py "/w/fw/$name.zip" "/w/$name"
	sh ci/cksum.sh "/w/$name"
done < /w/firmware
