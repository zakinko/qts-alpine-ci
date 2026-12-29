#!/bin/sh
# alp_ext.sh DIR: /home and /usr go from RAM to the disk, with Alpine in them
#
# mountall calls it with rootfs_ext mounted at DIR and before it looks for
# DIR/home and DIR/usr.  When both are there it deletes the ones in RAM, some
# 150 MB, and links to those of the disk.  The flash has no room for them a
# second time, so they are not in rootfs_ext but come from what is in RAM.
#
# DIR/alp/changes says what becomes of the programs of QTS:
#
#	link TARGET PATH	PATH becomes a link
#	move PATH NEW		PATH gets another name
#	remove PATH
ext=$1
b=/alp/bin/busybox

[ -f "$ext/alp/changes" ] && [ ! -e "$ext/usr" ] || exit 0
$b rm -rf "$ext/new"
$b mkdir "$ext/new" &&
    /alp/bin/coreutils --coreutils-prog=cp -a /home /usr "$ext/new/" || {
	# no room, or a disk that fails: QTS goes on in RAM as it was
	$b rm -rf "$ext/new"
	exit 1
}
while read -r what a c; do
	case $what in
	link)
		$b rm -rf "$ext/new$c"
		$b ln -s "$a" "$ext/new$c" ;;
	move)
		$b mv "$ext/new$a" "$ext/new$c" ;;
	remove)
		$b rm -rf "$ext/new$a" ;;
	esac
done < "$ext/alp/changes"
# mountall wants both, so usr is the last
$b mv "$ext/new/home" "$ext/home" && $b mv "$ext/new/usr" "$ext/usr"
$b rm -rf "$ext/new"
