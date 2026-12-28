#!/bin/sh
#
# alpine.sh W COMMAND...: run COMMAND as root in Alpine, with W as /w and this
# repository, read-only, as the current directory

set -eu
w=$1
shift
top=$(cd "$(dirname "$0")/.." && pwd)
exec sudo docker run --rm --privileged -v "$w:/w" -v "$top:/src:ro" -w /src \
    "${ALPINE:-alpine:3.25}" "$@"
