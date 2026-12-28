#!/bin/sh
#
# install.sh TREE SAMBA
#
# TREE   the root of QTS, e.g. /w/qb
# SAMBA  the directory that becomes /usr/local/samba, e.g. /w/smb/samba
#
# The scripts in both are the ones of QNAP, or have been here already.  Nothing
# is changed when edit.py does not know them.

usage()
{
	echo "usage: $0 TREE SAMBA" >&2
	exit 1
}

die()
{
	echo "$0: $*" >&2
	exit 1
}

[ $# -eq 2 ] || usage
here=`cd "\`dirname "$0"\`" && pwd` || exit 1
tree=`cd "$1" 2>/dev/null && pwd` || die "no directory $1"
samba=`cd "$2" 2>/dev/null && pwd` || die "no directory $2"
[ "$tree" != / ] || die "TREE is the running system"
[ -f "$tree/etc/init.d/nsswitch.sh" ] || die "$tree is not a tree of QTS"
[ -f "$samba/samba4.sh" ] && [ -f "$samba/lib/vfs/streams_depot.so" ] ||
    die "$samba is not the samba"

# The module goes with one build of samba, smbd refuses it otherwise.
grep -q 'SAMBA_4\.23\.15_PRIVATE_SAMBA' "$samba/lib/vfs/streams_depot.so" ||
    die "streams_depot.so is for samba 4.23.15"

# stage DIR FILE...: the changed files, in $work
stage()
{
	from=$1
	shift
	for f; do
		mkdir -p "$work/`dirname $f`"
		cp -p "$from/$f" "$work/$f" || die "no $from/$f"
		python3 -I "$here/edit.py" "$work/$f" || die "$f"
	done
}

# put DIR FILE...
put()
{
	to=$1
	shift
	for f; do
		cp "$work/$f" "$to/$f"
		chmod 755 "$to/$f"
	done
}

# $1: bin or sbin, $2: name of a program.  Puts the wrapper in its place and the
# program itself into real/, unless it is there already.
wrap()
{
	mkdir -p "$1/real"
	if [ "`dd if="$1/$2" bs=1 skip=1 count=3 2>/dev/null`" = ELF ]; then
		mv -f "$1/$2" "$1/real/$2"
	fi
	[ -f "$1/real/$2" ] || die "no program $1/$2"
	cp "$here/samba/$1/$2" "$1/$2.new"
	chmod 755 "$1/$2.new" "$1/real/$2"
	mv -f "$1/$2.new" "$1/$2"
}

work=`mktemp -d` || exit 1
trap 'rm -rf "$work"' EXIT
scripts="etc/init.d/hostname.sh etc/init.d/network.sh etc/init.d/nsswitch.sh"
stage "$samba" samba4.sh
stage "$tree" $scripts

set -e
put "$samba" samba4.sh
cd "$samba"
mkdir -p lib/security libexec
cp "$here"/samba/lib/security/*.so lib/security/
cp "$here/samba/lib/libnss_winbind.so.2" lib/
rm -f lib/vfs/streams_depot.so
cp "$here/samba/lib/vfs/streams_depot.so" lib/vfs/
cp "$here/samba/sbin/smb_account_check" sbin/
chmod 755 lib/security/*.so lib/libnss_winbind.so.2 lib/vfs/streams_depot.so \
    sbin/smb_account_check
wrap bin smbpasswd
wrap sbin smbd
# QTS starts smbd by this name too, for the disks on USB
ln -sfn smbd sbin/real/smbd_usb
rm -f lib/trashat.so
cp "$here/samba/lib/trashat.so" lib/
chmod 755 lib/trashat.so
# samba4.sh stops the rpc services only when it finds them here
[ -e libexec/samba ] || ln -s ../lib libexec/samba

cd "$tree"
put "$tree" $scripts
mkdir -p etc/pam.d usr/sbin
cp "$here/tree/etc/pam.d/samba" etc/pam.d/samba
chmod 644 etc/pam.d/samba
rm -f usr/sbin/nscd
cp "$here/tree/usr/sbin/nscd" usr/sbin/nscd
chmod 755 usr/sbin/nscd
echo "installed into $tree and $samba"
