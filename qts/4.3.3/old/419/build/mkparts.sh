#!/bin/sh
# mkparts.sh initrd rootfs_ext samba4.tgz apache_php5.tgz out
# The files of the update.  The kernel, RootFS2 and the packages that are not
# ours stay as in the official one, and so does update_img.sh, which runs in the
# system that is replaced.  mkupd.sh of old/x86 makes the update file.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
initrd=$1 ext=$2 samba=$3 apache=$4 out=$5
X=/o/419/fw/x

mkdir "$out"
cp -a "$X/uImage" "$X/rootfs2.img" "$X/update_img.sh" "$X/libssl.so.1.0.0" \
    "$X/libcrypto.so.1.0.0" "$X/fw_info" "$X/fw_info.conf" "$X/boot" \
    "$X/config" "$X/update" "$out/"
sh "$here/pack.sh" "$initrd" "$out/initrd.boot"

t=$(mktemp -d "$out.XXXXXX")
trap 'rm -rf "$t"' EXIT
ln "$ext" "$t/rootfs_ext.img" 2>/dev/null || cp "$ext" "$t/rootfs_ext.img"
tar cf - -C "$t" --numeric-owner --owner=0 --group=0 rootfs_ext.img |
    nice gzip -9n > "$out/rootfs_ext.tgz"

mkdir "$t/q"
tar xf "$X/qpkg.tar" -C "$t/q"
cp "$samba" "$t/q/samba4.tgz"
cp "$apache" "$t/q/apache_php5.tgz"
# avahi without what only the old one needs; nothing of QTS asks it over D-Bus
mkdir "$t/a"
tar xzf "$t/q/avahi0630.tgz" -C "$t/a"
[ -f "$t/a/usr/sbin/avahi-daemon" ]
ln -sf /alp/usr/sbin/avahi-daemon "$t/a/usr/sbin/avahi-daemon"
( cd "$t/a" && tar cf - --numeric-owner --owner=0 --group=0 * ) |
    nice gzip -9n > "$t/q/avahi0630.tgz"
( cd "$t/q" && tar cf - --numeric-owner --owner=0 --group=0 * ) \
    > "$out/qpkg.tar"

cd "$out"
for f in uImage initrd.boot rootfs2.img rootfs_ext.tgz qpkg.tar; do
	cksum "$f" > "$f.cksum"
done
# u-boot and update_img.sh have these limits: mtd1, mtd2 and mtd3
limit()
{
	[ "$(stat -c %s "$1")" -le "$2" ] || { echo "$1 is too big" >&2; exit 1; }
}
limit uImage 2097152
limit initrd.boot 9437184
limit rootfs2.img 3145728
cat ./*.cksum
