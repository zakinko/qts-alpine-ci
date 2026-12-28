#!/bin/sh
#
# key.sh MODEL: a name for what programs.sh of MODEL makes
#
# It changes with the files that ci/MODEL/sources lists.

set -eu
cd "$(dirname "$0")/.."
sources=$(cat "ci/$1/sources")
for f in $sources "ci/$1/programs.sh"; do
	find "$f" -type f
done | LC_ALL=C sort -u | tr '\n' '\0' | xargs -0 sha256sum | sha256sum | cut -c 1-16
