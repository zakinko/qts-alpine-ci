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
shell=18191 files=18200
U=http://127.0.0.1:$http/cgi-bin
. "$here/../vm.sh"
. "$here/../model/model"

boot()
{
	: > "$vm/console.log"
	forward=
	for p in $http:8080 $https:443 $smb:445 $web:80 $ftp:21 $ssh:22 $nfs:2049 $mountd:30000; do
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

# quick TODO [DATA]: what the page of the first setup asks for
quick()
{
	curl -sf -m 300 ${2:+-d "$2"} "$U/quick/quick.cgi?todo=$1"
}

apply()
{
	quick "$@" | grep -qi 'success' || fail "$1"
}

page()
{
	quick get_mode | grep -q .
}

finished()
{
	quick get_apply_status | grep -qi finish
}

# what the page of the first setup sends
setup()
{
	quick get_diskinfo > /dev/null
	apply set_mode 'mode=advanced'
	apply set_serverinfo 'SERVER_NAME=CITEST&HOMEFEATURE=no'
	apply set_password 'NO_CHANGE=YES'
	apply set_timeinfo "$(date '+time_mode=2&YEAR=%Y&MONTH=%-m&DAY=%-d&HOUR=%-H&MINUTE=%-M&SECOND=%-S&TIMEZONE=32')"
	apply set_networkinfo 'LAN_USAGE=DHCP'
	apply set_serviceinfo 'Samba_func=1&WebFileManager_func=1&FTP_func=1&NFS_func=1&Qweb_func=1&mysql_func=1'
	apply set_diskinfo 'select_mode=raid1&select_disk=1%7C2&FileSystem=EXT4&sEncrypt=no'
	quick do_quick > /dev/null || :
	say "the setup has started"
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

# login USER PASSWORD: the login of the web page, prints what it is known by
login()
{
	encoded=$(printf %s "$2" | openssl base64 -A)
	curl -sf -m 120 --data-urlencode "user=$1" --data-urlencode "pwd=$encoded" \
	    $U/authLogin.cgi | tr -d '\n' |
	    sed -n 's/.*<authPassed><!\[CDATA\[1.*/&/;T;s/.*<authSid><!\[CDATA\[\([^]]*\).*/\1/p' |
	    grep .
}

# the page for a new user, "tester"
new_user()
{
	sid=$(login admin admin) || fail "login"
	encoded=$(printf %s "$password" | openssl base64 -A)
	curl -sf -m 300 -o /dev/null --data-urlencode "a_passwd=$encoded" \
	    -d "a_username=tester&a_email=&a_description=&email=&ps=&sid=$sid" \
	    -d 'set_application_privilege=1&AFP=1&FTP=1&SAMBA=1&WEBDAV=1&WFM=1' \
	    -d 'rd_share_len=0&rw_share_len=0&no_share_len=0&gp_len=1&gp0=everyone' \
	    -d 'hidden=no&oplocks=1&create_priv=0&comment=&vol_no=1&recursive=1' \
	    -d 'send_mail=0&recycle_bin=0&recycle_bin_administrators_only=0&quota_type=custom' \
	    "$U/wizReq.cgi?wiz_func=user_create&action=add_user" || fail "a new user"
	login tester "$password" > /dev/null || fail "login of the new user"
	say "a new user"
}

https()
{
	[ "$(curl -skL -m 60 -o /dev/null -w '%{http_code}' https://127.0.0.1:$https/)" = 200 ]
}

web()
{
	[ "$(curl -sL -m 60 -o /dev/null -w '%{http_code}' http://127.0.0.1:$web/)" = 200 ]
}

# smb PASSWORD: put a file on the share and get it back
smb()
{
	(umask 077; printf 'username=tester\npassword=%s\n' "$1" > "$vm/auth")
	: > "$vm/back"
	smbclient //127.0.0.1/Public -p $smb -A "$vm/auth" -m SMB3 -t 120 \
	    -c "put $vm/data citest; get citest $vm/back; del citest" &&
	    cmp "$vm/data" "$vm/back"
}

shares()
{
	smbclient -L //127.0.0.1 -p $smb -A "$vm/auth" -m SMB3 -t 120 | grep -q Public
}

# ftp PASSWORD: the same by FTP, active, because the NAS reaches this machine
ftp()
{
	(umask 077; cat > "$vm/lftp" <<-E
	set net:max-retries 1; set net:timeout 60; set cmd:fail-exit yes
	set ftp:ssl-allow no; set ftp:passive-mode no; set ftp:port-ipv4 10.0.2.2
	open -p $ftp -u tester,$1 127.0.0.1
	put $vm/data -o Public/citest
	get Public/citest -o $vm/back
	rm Public/citest
	E
	)
	rm -f "$vm/back"
	lftp -f "$vm/lftp" && cmp "$vm/data" "$vm/back"
}

# nfs: the same by NFS 3
nfs()
{
	mkdir -p "$vm/mnt"
	sudo mount -t nfs -o "vers=3,proto=tcp,port=$nfs,mountproto=tcp,mountport=$mountd,nolock,soft,timeo=300,retrans=2" \
	    127.0.0.1:/Public "$vm/mnt" || return 1
	sudo cp "$vm/data" "$vm/mnt/citest" && sudo cmp "$vm/data" "$vm/mnt/citest" &&
	    sudo rm "$vm/mnt/citest"
	rc=$?
	sudo umount "$vm/mnt"
	return $rc
}

ssh()
{
	SSHPASS=$1 sshpass -e ssh -p $ssh -o StrictHostKeyChecking=no \
	    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=60 \
	    admin@127.0.0.1 true
}

# refused COMMAND: with a wrong password
refused()
{
	if "$@" "${password}x" > /dev/null 2>&1; then
		fail "$* with a wrong password"
	fi
}

services()
{
	until_ok 1800 "boot finished" booted
	until_ok 600 "login" login admin admin
	refused login admin
	[ -n "${user:-}" ] || new_user
	user=yes
	until_ok 600 "https" https
	until_ok 600 "the web server" web
	until_ok 600 "SMB: written and read" smb "$password"
	until_ok 300 "SMB: the list of the shares" shares
	refused smb
	until_ok 300 "FTP: written and read" ftp "$password"
	refused ftp
	until_ok 300 "NFS: written and read" nfs
	until_ok 300 "SSH" ssh admin
	refused ssh
	guest 300 < "$here/services.sh" || fail "services"
	say "services"
}

booted()
{
	echo '[ -s /tmp/.boot_fin ]' | guest 60
}

sudo apt-get update -q > /dev/null
sudo apt-get install -qy --no-install-recommends lftp nfs-common \
    qemu-system-x86 smbclient sshpass > /dev/null
[ "${ACCEL:-kvm}" != kvm ] || sudo chmod 666 /dev/kvm
password=$(openssl rand -hex 9)
head -c 20000000 /dev/urandom > "$vm/data"
truncate -s 100G "$vm/d1.img" "$vm/d2.img"
trap 'kill "$(cat "$vm/pid")" 2> /dev/null || :' EXIT

boot
until_ok 1800 "the page of the setup" page
setup
until_ok 3600 "the setup is finished" finished
update
down 1800 /sbin/reboot
boot
services
down 1800 /sbin/reboot
boot
services
down 1800 /sbin/poweroff
say "all passed"
