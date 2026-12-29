#!/bin/sh
# install.sh bin dir name...
# Put wrappers into dir.  bin is where QTS sees the programs of Alpine.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
bin=$1
dir=$2
shift 2
for n; do
	sed "s,@BIN@,$bin,g" "$here/$n" > "$dir/$n"
	chmod 755 "$dir/$n"
done
