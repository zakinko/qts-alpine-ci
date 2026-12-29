#!/bin/sh
# a86.sh DIR PACKAGE...: a tree of Alpine x86 (32 bit) from the packages of Alpine, on the x86_64 VM
# The keys come from the alpine-keys package of the VM, so apk checks the signatures.
[ $# -ge 2 ] || { echo "usage: $0 DIR PACKAGE..." >&2; exit 1; }
d=$1; shift
mkdir -p "$d/etc/apk/keys" || exit 1
cp /etc/apk/repositories "$d/etc/apk/"
cp /usr/share/apk/keys/x86/* "$d/etc/apk/keys/"
exec apk --root "$d" --arch x86 --initdb --no-cache add "$@"
