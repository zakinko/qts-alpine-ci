#!/bin/sh
# samba.sh OFFICIAL ALPINE SAMBA NSS HAVE OUT.tgz: samba4.tgz of QTS 4.2.6 with the Samba of Alpine
#	OFFICIAL	samba/ of the official one, for the links in private/
#	ALPINE		tree of a86.sh with the packages of "samba.sh packages"
#	SAMBA		usr/local/samba of the package samba-qts
#	NSS		libnss_winbind.so.2 of nss/build.sh
#	HAVE		the tree of mkroot.sh: its libraries are not copied again
set -eo pipefail
[ "$1" != packages ] || { echo alpine-baselayout-data acl-libs libattr gnutls libtirpc libldap popt readline zlib krb5-conf icu-libs tar; exit; }
[ $# = 6 ] || { echo "usage: $0 OFFICIAL ALPINE SAMBA NSS HAVE OUT.tgz" >&2; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); q=$1 a=$2 p=$3 nss=$4 have=$5 out=$6
t=$(mktemp -d "$out.XXXXXX"); trap 'rm -rf "$t"' EXIT
d=$t/samba; mkdir -p "$d"; cp -a "$p/." "$d/"
rm -rf "$d/private" "$d/var"; cp -a "$q/private" "$d/"; mkdir -p "$d/var/lib"
for n in cache lock locks run; do mkdir "$d/var/$n"; done
rm -f "$d"/lib/*.so "$d"/bin/smbtorture "$d"/bin/cifsdd "$d"/bin/smbspool* "$d"/bin/mdsearch "$d"/bin/gentest "$d"/bin/locktest \
	"$d"/bin/masktest "$d"/bin/ndrdump "$d"/bin/samba-tool "$d"/bin/samba-regedit "$d"/bin/smbtar "$d"/lib/vfs/snapper.so "$d"/lib/vfs/io_uring.so
mkdir "$t/root"; cp -a "$a/." "$t/root/"

# the modules and the libraries of Samba find each other by their RPATH; the rest is taken from Alpine
mkdir -p "$t/root/usr/lib/smb"
find "$d" -type f \( -name '*.so*' -o -perm -100 \) | while read -r f; do cp "$f" "$t/root/usr/lib/smb/"; done
find "$d/lib" -name '*.so.*' -type l | while read -r f; do cp "$f" "$t/root/usr/lib/smb/"; done
python3 -I "$h/take.py" "$t/root" "$t/x" $(cd "$t/root"; ls usr/lib/smb/*)
rm -r "$t/x/alp/usr/lib/smb"
( cd "$t/x/alp"; find . ! -type d ) | while read -r f; do
	for r in i r; do if [ -e "$have/$r/alp/$f" ]; then rm -f "$t/x/alp/$f"; fi; done
done
mv "$t/x/alp" "$d/alp"

# The programs of QNAP ask winbindd through a module of the C library they have. nss/build.sh makes it
# from this Samba. The wins module is left out: it needs ten libraries of the old Samba with the names
# of the new ones. The C library passes over it, so only a name that neither hosts nor the DNS knows is
# not looked for with NetBIOS.
cp "$nss" "$d/lib/libnss_winbind.so"
ln -s /alp/bin/tar "$d/bin/tar"
tar cf - -C "$t" --sort=name --numeric-owner --owner=0 --group=0 samba | nice gzip -9n > "$out"
du -sk "$d" "$d"/*; ls -l "$out"
