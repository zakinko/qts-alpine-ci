#!/bin/sh
#
# test.sh W: start W/vm, set it up and test it
#
# On the runner, with KVM.  QTS sees the boot disk and two disks where the NAS
# of ci/model has them.  It is started twice: the first time it is set up, the
# second time it has to come up with what was set.

set -eu
[ $# -eq 1 ] || { echo "there is no test of the official firmware here" >&2; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
W=$1
vm=$W/vm
http=18080 https=18443 smb=18445 serial=18191
U=http://127.0.0.1:$http/cgi-bin
start=$(date +%s)
. "$here/../model/model"

say()
{
	printf '%5d s  %s\n' $(($(date +%s) - start)) "$*"
}

# With what the kernel said last, for the case that something does not come up;
# without the lines that have an address or a serial number.
fail()
{
	say "FAILED: $*"
	tr -d '\r' < "$vm/console.log" | grep -a '^\[ *[0-9]' |
	    grep -aviE '([0-9a-f]{2}[:-]){5}[0-9a-f]{2}|([0-9]{1,3}\.){3}[0-9]|serial|s/n|hwsn|uuid' |
	    tail -n 25 | cut -c 1-160
	guest 120 < "$here/state.sh" || :
	curl -s -m 20 -o /dev/null -w "from outside: %{http_code}, %{size_download} bytes, %{errormsg}\n" \
	    "$U/quick/quick.cgi?todo=get_apply_status" || :
	exit 1
}

running()
{
	kill -0 "$(cat "$vm/pid")" 2> /dev/null
}

# until_ok SECONDS WHAT COMMAND...
until_ok()
{
	limit=$(($(date +%s) + $1)) what=$2
	shift 2
	until "$@" > /dev/null 2>&1; do
		running || fail "the VM has gone while waiting for: $what"
		[ "$(date +%s)" -lt $limit ] || fail "not in time: $what"
		sleep 5
	done
	say "$what"
}

# disk N: a disk of 200 GB, bigger than the runner has; only what is written
# takes place
disk()
{
	printf '%s' "id=d$1,file=$vm/d$1.img,format=raw,if=none,cache=unsafe,discard=unmap,detect-zeroes=unmap"
}

boot()
{
	rm -f "$vm/console.log"
	# shellcheck disable=SC2046
	qemu-system-x86_64 $(machine) -display none -no-reboot \
	    -kernel "$vm/bzImage" -initrd "$vm/initrd" \
	    -append console=ttyS0,115200 \
	    -drive "id=e,file=$vm/emmc.img,format=raw,if=none,cache=unsafe" \
	    -device sd-card,drive=e \
	    -drive "$(disk 1)" -device ide-hd,drive=d1,bus=s.0 \
	    -drive "$(disk 2)" -device ide-hd,drive=d2,bus=s.1 \
	    -netdev user,id=n,hostfwd=tcp:127.0.0.1:$http-:8080,hostfwd=tcp:127.0.0.1:$https-:443,hostfwd=tcp:127.0.0.1:$smb-:445 \
	    -device e1000e,netdev=n,romfile= \
	    -serial "file:$vm/console.log" \
	    -serial tcp:127.0.0.1:$serial,server,nowait \
	    -monitor "unix:$vm/monitor,server,nowait" \
	    < /dev/null > "$vm/qemu.log" 2>&1 &
	echo $! > "$vm/pid"
	say "started"
}

guest()
{
	python3 -I "$here/../guest.py" $serial "$1"
}

# quick TODO [ARGUMENTS]: what the page of the first setup asks for
quick()
{
	curl -sf -m 400 "$U/quick/quick.cgi?todo=$1${2:-}"
}

apply()
{
	quick "$@" | grep -q '<Result>success' || fail "$1"
}

answers()
{
	quick get_apply_status
}

finished()
{
	quick get_apply_status | grep -q apply_finish
}

setup()
{
	encoded=$(printf %s "$password" | openssl base64 -A |
	    sed 's/+/%2B/g;s,/,%2F,g;s/=/%3D/g')
	quick get_all > /dev/null
	quick get_diskinfo > /dev/null
	apply set_serverinfo '&SERVER_NAME=CITEST'
	apply set_password "&administrator_user=tester&administrator_passwd=$encoded&bind_admin_to_qid=0"
	apply set_timeinfo '&time_mode=3&TIMEZONE=Asia/Tokyo&SPECIFIC_SERVER=pool.ntp.org'
	apply set_networkinfo '&LAN_USAGE=DHCP'
	apply do_quick '&skip_create_pool=0'
	say "the setup has started"
}

# login PASSWORD: the login of the web page
login()
{
	encoded=$(printf %s "$1" | openssl base64 -A)
	curl -sf -m 60 --data-urlencode user=tester --data-urlencode "pwd=$encoded" \
	    $U/authLogin.cgi | grep -q '<authPassed><!\[CDATA\[1'
}

https()
{
	[ "$(curl -skL -m 30 -o /dev/null -w '%{http_code}' https://127.0.0.1:$https/)" = 200 ]
}

# smb PASSWORD: put a file on the share and get it back
smb()
{
	(umask 077; printf 'username=tester\npassword=%s\n' "$1" > "$vm/auth")
	: > "$vm/back"
	smbclient //127.0.0.1/Public -p $smb -A "$vm/auth" -m SMB3 \
	    -c "put $vm/data citest; get citest $vm/back; del citest" &&
	    cmp "$vm/data" "$vm/back"
}

services()
{
	until_ok 900 "login" login "$password"
	if login "$password"x; then
		fail "login with a wrong password"
	fi
	until_ok 600 "https" https
	until_ok 600 "SMB: written and read" smb "$password"
	if smb "$password"x > /dev/null 2>&1; then
		fail "SMB with a wrong password"
	fi
	{ printf "P='%s'\n" "$password"; cat "$here/nfs.sh"; } | guest 1500 ||
	    fail "NFS"
	say "NFS"
	guest 1500 < "$here/sign.sh" || fail "signatures"
	say "signatures"
	echo 'n=$(dmesg | grep -c segfault); echo "$n segfaults"; [ $n = 0 ]' |
	    guest 60 || fail "segfaults"
}

poweroff()
{
	echo '(sleep 2; /sbin/poweroff) > /dev/null 2>&1 &' | guest 60
	i=0
	while running; do
		i=$((i + 1))
		[ $i -lt 180 ] || fail "it does not power off"
		sleep 5
	done
	say "powered off"
}

booted()
{
	said 'boot finished'
}

said()
{
	tr -d '\r' < "$vm/console.log" | grep -aq "$1"
}

# replug: take the network cable out and put it back
replug()
{
	for state in off on; do
		echo "set_link n $state" |
		    nc -N -w 2 -U "$vm/monitor" > /dev/null || :
		sleep 10
	done
	say "the network cable: out and in again"
}

# Without a disk QTS asks for an address when it hears that the cable is in.
# The card of the VM has its link before anybody listens, so say it again.
first_page()
{
	until_ok 1500 "QTS waits for the setup" said 'default password for "admin"'
	sleep 30
	answers > /dev/null 2>&1 || replug
	until_ok 300 "the page of the setup" answers
}

sudo apt-get update -q > /dev/null
sudo apt-get install -qy --no-install-recommends ovmf qemu-system-x86 \
    smbclient > /dev/null
sudo chmod 666 /dev/kvm
password=$(openssl rand -hex 9)
head -c 20000000 /dev/urandom > "$vm/data"
truncate -s 200G "$vm/d1.img" "$vm/d2.img"
trap 'kill "$(cat "$vm/pid")" 2> /dev/null || :' EXIT

boot
first_page
setup
until_ok 3000 "the setup is finished" finished
services
poweroff
boot
until_ok 3600 "boot finished" booted
services
poweroff
say "all passed"
