#!/bin/sh
#
# src.sh COMMON DIR [MODEL]: put together what a run works with, in DIR
#
# COMMON is a clone of qts-alpine-ci, and MODEL the directory of a NAS in the
# repository for its architecture.  Its file "qts" says which version of QTS it
# has.  DIR gets
#
#	what is the same for all
#	qts/VERSION	its directories over them, its files in ci/qts
#	MODEL		in ci/model
#
# so the scripts see one tree, and nothing is there twice.

set -eu
[ $# -ge 2 ] || { echo "usage: $0 COMMON DIR [MODEL]" >&2; exit 1; }
common=$1 dir=$2 model=${3:-}
mkdir -p "$dir"
for d in build ci old patches tests; do
	cp -R "$common/$d" "$dir/"
done
[ -n "$model" ] || exit 0
mkdir -p "$dir/ci/model" "$dir/ci/qts"
cp -R "$model/." "$dir/ci/model/"
version=$common/qts/$(cat "$model/qts")
[ -d "$version" ] || exit 0
for f in "$version"/*; do
	if [ -d "$f" ]; then
		cp -R "$f" "$dir/"
	else
		cp "$f" "$dir/ci/qts/"
	fi
done
