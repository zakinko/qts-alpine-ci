#!/bin/sh
#
# finish.sh [-b BOARD] [-k KEY] [-u UCODE] [-t MODEL] IN OUT
#
# Make the boot files of one NAS (OUT) from those that mkimg.sh has made (IN).
# This is the same as build.sh of qnap-unofficial-fw does with the files of
# QTS: an overlay goes behind the initrd and the microcode in front of it.
# It runs on the NAS, where the key is, and in the VM.  QTS has no cpio that
# writes, so mkcpio.py of the app does it.
#
#	-b BOARD	files of the board, data/board of the app
#	-k KEY		directory with key.pem and cert.pem, data/key of the app:
#			sign, and accept that certificate besides the one of
#			QNAP for the firmware
#	-u UCODE	microcode, "-" for none; ucode.img of extra.sh otherwise
#	-t MODEL	for the VM only: allow the key for tests, and take MODEL
#			as model.conf, which QTS cannot find out without the board
#
# Without -k there is no certificate in the result and QTS checks it with the
# key of QNAP alone.  UFW_RELEASE and UFW_BASE are for the page of the app.

umask 022
PATH=$PATH:/sbin:/usr/sbin
here=`dirname "$0"`
base=TS-X53D
model=TS-X53B
baseplat=X86_GEMINILAKE
plat=X86_APOLLOLAKE
extra=${EXTRA:-${W:-/w}/extra}
[ -d "$extra" ] || extra=$here	# the app has it all in one directory
board=${W:-/w}/board key= test= ucode=$extra/ucode.img

die()
{
	echo "finish.sh: $*" >&2
	exit 1
}

usage()
{
	echo "usage: $0 [-b BOARD] [-k KEY] [-u UCODE] [-t MODEL] IN OUT" >&2
	exit 1
}

sign()
{
	openssl cms -sign -binary -md sha256 -in "$1" -signer "$key/cert.pem" \
	    -inkey "$key/key.pem" -outform PEM -out "$1.sign" || die "sign $1"
	openssl cms -verify -binary -inform PEM -in "$1.sign" -content "$1" \
	    -CAfile "$key/cert.pem" -no-CApath -no-CAstore -purpose any \
	    -out /dev/null 2>"$w/err" || die "the signature of $1: `cat "$w/err"`"
}

# replace FILE OLD NEW: one line that has to be there
replace()
{
	[ "`grep -cxF "$2" "$1"`" = 1 ] || die "$1 changed: $2"
	sed -i "s/^$2\$/$3/" "$1"
}

# what the overlay changes, out of the initrd of IN
unpack()
{
	mkdir -p "$w/o" "$tree" || die "no space"
	(cd "$tree" && lzma -dc | cpio -idm 2>/dev/null) < "$1/initrd.boot"
	for f in etc/platform.conf etc/init.d/cs_fw_verify.sh \
	    etc/default_config/uLinux.conf etc/config/uLinux.conf \
	    etc/default_config/Model_Name.conf etc/config/Model_Name.conf; do
		[ -f "$tree/$f" ] || die "no $f in the initrd"
	done
	[ ! -e "$tree/etc/unofficial-fw.pem" ] || die "$1 is finished already"
}

overlay()
{
	mkdir -p "$o/etc/init.d" "$o/etc/rcS.d" "$o/sbin"
	cp -r "$board/." "$o/" || die "no board"
	ls "$o"/etc/model_Q*.conf > /dev/null 2>&1 || die "no model in $board"
	cp "$tree/etc/platform.conf" "$o/etc/"
	replace "$o/etc/platform.conf" "Platform = $baseplat" "Platform = $plat"
	for d in default_config config; do
		mkdir -p "$o/etc/$d"
		cp "$tree/etc/$d/uLinux.conf" "$tree/etc/$d/Model_Name.conf" "$o/etc/$d/"
		replace "$o/etc/$d/uLinux.conf" "Model = $base" "Model = $model"
		sed -i "s/^Model Name = $base\$/Model Name = $model/" "$o/etc/$d/uLinux.conf"
		replace "$o/etc/$d/Model_Name.conf" $base $model
	done

	cp "$extra/speaker-unmute" "$o/sbin/" || die "no speaker-unmute"
	cat > "$o/etc/rcS.d/S52speaker" <<-'X'
	#!/bin/sh
	[ "$1" = start ] || exit 0
	[ -e /sys/bus/platform/devices/INT3452:00/driver ] || /sbin/speaker-unmute on
	X
	chmod 755 "$o/sbin/speaker-unmute" "$o/etc/rcS.d/S52speaker"

	[ -z "$UFW_RELEASE" ] || printf 'version=%s\nbase=%s\n' \
	    "$UFW_RELEASE" "$UFW_BASE" > "$o/etc/unofficial-fw.build"
	[ -z "$test" ] || cp "$test" "$o/etc/model.conf" || die "$test"
	[ -n "$key" ] || return 0
	cp "$key/cert.pem" "$o/etc/unofficial-fw.pem"
	chmod 644 "$o/etc/unofficial-fw.pem"
	v=etc/init.d/cs_fw_verify.sh
	bash "$extra/patch_verify.sh" "$tree/$v" "$o/$v" || die "$v"
}

while getopts b:k:t:u: c; do
	case $c in
	b)	board=$OPTARG;;
	k)	key=$OPTARG;;
	t)	test=$OPTARG;;
	u)	ucode=$OPTARG;;
	*)	usage;;
	esac
done
shift $((OPTIND - 1))
[ $# -eq 2 ] || usage
[ ! -e "$2" ] || die "$2 exists"
if [ -n "$key" ]; then
	[ -s "$key/key.pem" ] || die "no key in $key"
	openssl x509 -in "$key/cert.pem" -noout -subject | grep -q 'VM test only' &&
	    [ -z "$test" ] && die "this is the key for tests"
fi

# not in /tmp, that is 64 MB on the NAS
w=$2.tmp.$$ tree=$w/tree o=$w/o
mkdir "$w" || exit 1
trap 'rm -rf "$w"' EXIT
trap 'exit 1' INT TERM HUP
unpack "$1"
overlay
rm -rf "$tree"
cp -r "$1" "$2" || die "cp"

i=$2/initrd.boot
[ "$ucode" != - ] || ucode=/dev/null
[ -e "$ucode" ] || die "no microcode"
py=/mnt/ext/opt/Python/bin/python
[ -x "$py" ] || py=python3
"$py" "$extra/mkcpio.py" "$o" "$w/ovl" || die "mkcpio.py"
cat "$ucode" "$i" > "$w/initrd" || die "initrd"
n=`stat -c %s "$w/initrd"`
dd if=/dev/zero bs=1 count=$(((4 - n % 4) % 4)) 2>/dev/null >> "$w/initrd"
cat "$w/ovl" >> "$w/initrd" && cat "$w/initrd" > "$i" || die "initrd"

name=`cut -d' ' -f3 "$i.cksum"`
(cd "$2" && cksum initrd.boot) | sed "s,[^ ]*\$,$name," > "$w/sum"
cat "$w/sum" > "$i.cksum"
if [ -z "$key" ]; then
	echo "no key: the firmware is not signed"
	exit 0
fi
for f in initrd.boot qpkg.tar rootfs2.bz; do
	sign "$2/$f"
done
