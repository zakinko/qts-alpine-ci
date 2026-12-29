#!/bin/sh
#
# test.sh W [official]: start W/vm, set it up, update it and test it
#
# On the runner, with KVM.  The first setup alone leaves a NAS without Samba and
# without a web server: these come with an update, so the same firmware is
# given to update.sh, as from the page.  Then all of it has to work, and again
# after one more boot.
# With "official" it is the firmware of QNAP as it is, to compare with.

set -eu
here=$(cd "$(dirname "$0")" && pwd)
W=$1 kind=${2:-alpine}
vm=$W/vm/$kind
http=18080 https=18443 smb=18445 web=18081 ftp=18021 ssh=18022 nfs=18049 mountd=18030
afp=18548
shell=18191 files=18200
. "$here/../vm.sh"
. "$here/../client.sh"
. "$here/more.sh"
. "$here/../model/model"

boot()
{
	: > "$vm/console.log"
	forward=
	for p in $http:8080 $https:443 $smb:445 $web:80 $ftp:21 $ssh:22 $nfs:2049 $mountd:30000 $afp:548; do
		forward="$forward,hostfwd=tcp:127.0.0.1:${p%:*}-:${p#*:}"
	done
	disk=format=raw,if=none,cache=unsafe,discard=unmap,detect-zeroes=unmap
	# shellcheck disable=SC2046
	qemu-system-x86_64 $(machine "$vm" "${ACCEL:-kvm}") -nodefaults \
	    -display none -vga std -no-reboot \
	    -kernel "$vm/bzImage" -initrd "$vm/initrd" \
	    -append 'console=ttyS0,115200 root=/dev/ram0 rw 8250.nr_uarts=4 ramdisk_size=163840 panic=5' \
	    -drive "id=d1,file=$vm/d1.img,$disk" -drive "id=d2,file=$vm/d2.img,$disk" \
	    -netdev "user,id=n$forward" -device e1000e,netdev=n,romfile= \
	    -serial "file:$vm/console.log" \
	    -serial tcp:127.0.0.1:$shell,server,nowait \
	    < /dev/null > "$vm/qemu.log" 2>&1 &
	echo $! > "$vm/pid"
	say "started"
}

# The page puts the file into /mnt/update and calls update.sh.
update()
{
	(cd "$vm" && exec python3 -m http.server --bind 127.0.0.1 $files) \
	    > /dev/null 2>&1 &
	server=$!
	{
		echo "url=http://10.0.2.2:$files"
		cat "$here/update.sh"
	} | guest 2400 || fail "the update"
	kill $server
	say "the update is on the boot disk"
}

services()
{
	until_ok 1800 "boot finished" booted
	until_ok 600 "login" login admin admin
	refused login admin
	[ -n "${user:-}" ] || new_user 1
	user=yes
	failed=
	try 300 "https" https
	try 300 "the web server" web
	try 300 "SMB: written and read" smb "$password"
	try 300 "SMB: the list of the shares" shares
	refused smb
	try 300 "FTP: written and read" ftp "$password"
	refused ftp
	try 300 "NFS: written and read" nfs
	try 300 "SSH" ssh admin
	refused ssh
	try 600 "smb.sh has ended" settled
	guest 300 < "$here/../services.sh" || failed="$failed; services"
	[ -z "$failed" ] || fail "$failed"
	say "services"
}

booted()
{
	echo '[ -s /tmp/.boot_fin ]' | guest 60
}

# a new user or a right to a share starts Samba again, and nmbd comes last
settled()
{
	echo '! ps w | grep -q "[s]mb\.sh"' | guest 60
}

sudo apt-get update -q > /dev/null
sudo apt-get install -qy --no-install-recommends lftp nfs-common \
    qemu-system-x86 smbclient sshpass > /dev/null
[ "${ACCEL:-kvm}" != kvm ] || sudo chmod 666 /dev/kvm
truncate -s 100G "$vm/d1.img" "$vm/d2.img"
trap 'kill "$(cat "$vm/pid")" 2> /dev/null || :' EXIT

boot
until_ok 1800 "the page of the setup" page
ramdisk
setup raid1 1%7C2
until_ok 3600 "the setup is finished" finished
update
down 1800 /sbin/reboot
boot
services
more
spoil || fail "the first copy cannot be changed"
down 1800 /sbin/reboot
boot
services
second_copy || fail "the start was not from the second copy"
say "started from the second copy"
down 1800 /sbin/poweroff
say "all passed"
