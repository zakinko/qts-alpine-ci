#!/bin/sh
#
# test.sh W: our musl and gcompat, from W/programs, against the glibc of Debian
#
# Makes W/deb and W/alp out of the images of Debian and Alpine.  W/alp gets our
# loader where the one of glibc is, as build/tree.sh does it.

set -eu
here=$(cd "$(dirname "$0")" && pwd)
W=$1

# rootfs IMAGE DIR COMMAND: what is in IMAGE after COMMAND
rootfs()
{
	mkdir -p "$2"
	id=$(sudo docker create "$1" sh -c "$3")
	sudo docker start -a "$id" > "$2.log" 2>&1 || { tail "$2.log"; exit 1; }
	sudo docker export "$id" | sudo tar xf - -C "$2"
	sudo docker rm "$id" > /dev/null
	sudo mount -t proc proc "$2/proc"
	sudo mount --bind /dev "$2/dev"
}

rootfs debian:13 "$W/deb" 'apt-get update && apt-get install -y gcc libc6-dev'
rootfs alpine:3.25 "$W/alp" 'apk upgrade && apk add coreutils libstdc++ libucontext musl-obstack'
sudo sh -eu -c '
	cd "$1/alp"
	cp ../programs/new3.so lib/libgcompat.so.0
	cp ../programs/ldmusl.new lib/ld-musl-x86_64.so.1.new
	chmod 755 lib/ld-musl-x86_64.so.1.new lib/libgcompat.so.0
	mv lib/ld-musl-x86_64.so.1.new lib/ld-musl-x86_64.so.1
	ln -s ld-musl-x86_64.so.1 lib/ld-linux-x86-64.so.2
	ln -s libgcompat.so.0 lib/libresolv.so.2
	[ -e lib64 ] || ln -s lib lib64' sh "$W"
ret=0
echo "== status, tests/musl"
sudo sh "$here/../../tests/musl/run.sh" "$W/deb" "$W/alp" || ret=1
echo "== output"
sudo sh "$here/compare.sh" "$W/deb" "$W/alp" || ret=1
exit $ret
