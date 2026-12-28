#!/bin/sh
#
# fetch.sh LIST DIR: the official firmware, from QNAP
#
# LIST has a line "NAME SUM URL MODEL_ID" for each file.  SUM is a sha256, or the
# MD5 that QNAP gives when newest.py has found the file.  Nothing of the files
# may leave the machine: no artifact, no cache, and no contents in the log.

set -eu
[ $# -eq 2 ] || { echo "usage: $0 LIST DIR" >&2; exit 1; }
mkdir -p "$2"
while read -r name sum url id; do
	f=$2/$name.zip
	curl -sSf -m 900 -o "$f" "$url"
	case ${#sum} in
	64) tool=sha256sum ;;
	32) tool=md5sum ;;
	*) echo "$name: this is no sum: $sum" >&2; exit 1 ;;
	esac
	echo "$sum  $f" | $tool -c - > /dev/null
	echo "$name: ${url##*/}, $(stat -c %s "$f") bytes, the $tool is right"
done < "$1"
