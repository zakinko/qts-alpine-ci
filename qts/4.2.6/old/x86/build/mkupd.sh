#!/bin/sh
# mkupd.sh OFFICIAL_INITRD MODEL VERSION BUILD PARTSDIR OUT.img
# The update file of QTS 4.x: a tar.gz of PARTSDIR, of which PC1 encrypts the first 1 MB, and 74 bytes
# that name the model.  PC1 comes out of the official ramdisk, e.g. mkupd.sh i TS-459 4.2.6 20240618 p a.img
# MODEL is what the update page compares: TS-459, TS-439PROII, TS-439PROII+, TS-439, TS-419P.
set -e
[ $# -eq 6 ] || { sed -n 2,5p "$0" >&2; exit 1; }
root=$1 model=$2 ver=$3 bn=$4 parts=$5 out=$6

# Nothing that writes to the BIOS or another chip goes into an unofficial firmware
for f in flashrom flashrom.img dmidecode update_bios.sh update_ec.sh update_asm1062.sh gl352x_update.sh sas_fw; do
	[ ! -e "$parts/$f" ] || { echo "$0: $f must not be in $parts" >&2; exit 1; }
done
# what an interrupted mkqpkg.sh or mkext.sh leaves
for f in "$parts"/*.tar.* "$parts"/*.tgz.*; do
	case $f in *.cksum|*'*') ;; *) echo "$0: $f must not be there" >&2; exit 1 ;; esac
done
# update_img.sh stops halfway without these, so look now
if [ -f "$parts/uImage" ]; then		# TS-419
	list="uImage initrd.boot rootfs2.img rootfs_ext.tgz qpkg.tar"
else
	list="bzImage initrd.boot rootfs2.bz rootfs_ext.tgz qpkg.tar"
fi
for f in $list; do
	[ -s "$parts/$f" ] && [ -s "$parts/$f.cksum" ] || { echo "$0: no $f or its cksum" >&2; exit 1; }
	[ "$(cksum < "$parts/$f")" = "$(cut -d ' ' -f 1,2 "$parts/$f.cksum")" ] || { echo "$0: $f.cksum is wrong" >&2; exit 1; }
done
for f in update_img.sh libssl.so.1.0.0 libcrypto.so.1.0.0; do
	[ -f "$parts/$f" ] || { echo "$0: no $f" >&2; exit 1; }
done

w=$(mktemp -d "$root/tmp/upd.XXXXXX"); trap 'rm -rf "$w"' EXIT
r=${w#"$root"}
# the parts are compressed already
tar cf - -C "$parts" --owner=0 --group=0 --numeric-owner . | gzip -1 > "$w/t"
chroot "$root" /sbin/PC1 e QNAPNASVERSION4 "$r/t" "$r/e" >/dev/null
[ "$(stat -c %s "$w/e")" = "$(stat -c %s "$w/t")" ] || { echo "$0: PC1 failed" >&2; exit 1; }
# "icpnas", the number of encrypted bytes (little endian), then four fields of 16 bytes
field() { printf %s "$1" | dd bs=16 count=1 conv=sync 2>/dev/null; }
n=$(stat -c %s "$w/t"); [ "$n" -gt 1048576 ] || { echo "$0: too small" >&2; exit 1; }
{ cat "$w/e"; printf 'icpnas\000\000\020\000'; field "$model"; field "$ver"; field "$bn"; head -c 16 /dev/zero; } > "$w/i"
# read it back the way update.sh does
chroot "$root" /sbin/PC1 d QNAPNASVERSION4 "$r/i" "$r/b" >/dev/null
cmp "$w/t" "$w/b" || { echo "$0: PC1 does not give the same back" >&2; exit 1; }
mv "$w/i" "$out"
echo "$out $(stat -c %s "$out") bytes"
