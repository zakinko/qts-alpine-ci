#!/bin/sh
#
# fetch.sh MODEL DIR: the official firmware of MODEL, from QNAP
#
# ci/MODEL/firmware has a line "NAME SHA256 URL" for each file.  Nothing of it
# may leave the machine: no artifact, no cache, and no contents in the log.

set -eu
[ $# -eq 2 ] || { echo "usage: $0 MODEL DIR" >&2; exit 1; }
list=$(dirname "$0")/$1/firmware
mkdir -p "$2"
while read -r name sum url; do
	curl -sSf -m 900 -o "$2/$name.zip" "$url"
	echo "$sum  $2/$name.zip" | sha256sum -c - > /dev/null
	echo "$name: $(stat -c %s "$2/$name.zip") bytes, the sum is right"
done < "$list"
