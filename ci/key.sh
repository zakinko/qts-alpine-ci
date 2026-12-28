#!/bin/sh
#
# key.sh: a name for what programs.sh makes
#
# It changes with the files that ci/sources and ci/qts/sources list.

set -eu
cd "$(dirname "$0")/.."
sources=$(cat ci/sources)
[ ! -f ci/qts/sources ] || sources="$sources $(cat ci/qts/sources)"
for f in $sources; do
	find "$f" -type f
done | LC_ALL=C sort -u | tr '\n' '\0' | xargs -0 sha256sum | sha256sum | cut -c 1-16
