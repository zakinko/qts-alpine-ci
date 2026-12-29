#!/bin/sh
#
# test.sh W [official]: start W/vm, set it up and test it
#
# On the runner.  The NAS has 1 GB and no KVM, so this takes hours.  It is
# started four times: for the setup, which ends with a reboot; then the disk gets
# what a firmware update leaves there; with that; and once more, to see that all
# of it stays.
# With "official" it is the firmware of QNAP as it is, to compare with.

set -eu
here=$(cd "$(dirname "$0")" && pwd)
W=$1 kind=${2:-alpine}
vm=$W/vm/$kind
export PORT=${PORT:-19100}
http=$PORT smb=$((PORT + 2)) https=$((PORT + 3)) shell=$((PORT + 9)) files=$((PORT + 20))
U=http://127.0.0.1:$http/cgi-bin
start=$(date +%s)
stuck=0 failed=
spliced=yes
exec 3>&1

say()
{
	printf '%5d s  %s\n' $(($(date +%s) - start)) "$*"
}

fail()
{
	say "FAILED: $*"
	guest 300 < "$here/../doing.sh" || console
	exit 1
}

# what QEMU and the kernel said last, without the lines that have an address or
# a serial number
console()
{
	tail -n 10 "$vm/err" | cut -c 1-200
	[ ! -f "$vm/log" ] || tr -d '\r' < "$vm/log" |
	    grep -aviE '([0-9a-f]{2}[:-]){5}[0-9a-f]{2}|([0-9]{1,3}\.){3}[0-9]|serial|s/n|hwsn|uuid' |
	    tail -n 25 | cut -c 1-160
}

gone()
{
	say "FAILED: the VM has gone, waiting for: $1"
	console
	exit 1
}

running()
{
	kill -0 "$(cat "$vm/run")" 2> /dev/null
}

# in_time SECONDS WHAT COMMAND...: does it work in time?
in_time()
{
	limit=$(($(date +%s) + $1)) what=$2
	shift 2
	until "$@" > "$vm/last" 2>&1; do
		running || gone "$what"
		[ "$(date +%s)" -lt $limit ] || {
			grep -o 'NT_STATUS_[A-Z_]*' "$vm/last" | sort | uniq -c
			return 1
		}
		sleep 10
	done
	say "$what"
}

# until_ok SECONDS WHAT COMMAND...: the test ends when it does not work
until_ok()
{
	in_time "$@" || fail "not in time: $2"
}

# try SECONDS WHAT COMMAND...: go on, and fail at the end
try()
{
	in_time "$@" || {
		say "not in time: $2"
		failed="$failed; $2"
	}
}

boot()
{
	TIME=20000 python3 -I "$here/run.py" "$vm" < /dev/null > "$vm/err" 2>&1 3>&- &
	echo $! > "$vm/run"
	say "started"
}

guest()
{
	python3 -I "$here/../guest.py" $shell "$1"
}

quick()
{
	curl -sf -m 600 "$U/quick/quick.cgi?todo=$1${2:-}"
}

apply()
{
	quick "$@" | grep -q '<Result>success' || fail "$1"
}

page()
{
	quick get_apply_status | grep -q .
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
	apply set_password "&administrator_user=tester&administrator_passwd=$encoded"
	apply set_timeinfo '&time_mode=3&TIMEZONE=Asia/Tokyo&SPECIFIC_SERVER=pool.ntp.org'
	apply set_networkinfo '&LAN_USAGE=DHCP'
	apply set_serviceinfo '&Samba_func=1&NFS_func=1&WebFileManager_func=1'
	apply do_quick
	say "the setup has started"
}

# The flash is not there, so the disk gets what an update would put on it.
update()
{
	(cd "$vm/update" && exec python3 -m http.server --bind 127.0.0.1 $files) \
	    > /dev/null 2>&1 &
	server=$!
	{
		echo "cd /mnt/HDA_ROOT && mkdir -p update && cd update || exit 1"
		for f in "$vm"/update/*; do
			echo "wget -q http://10.0.2.2:$files/${f##*/} || { echo no ${f##*/}; df -k .; free; exit 1; }"
		done
		echo 'sync; for f in *.cksum; do set -- $(cat $f); [ "$1" = "$(cksum ${f%.cksum} | cut -d" " -f1)" ] || { echo "$f: wrong"; exit 1; }; done'
	} | guest 3000 || fail "the files of the update"
	kill $server
	say "the files of the update are on the disk"
}

login()
{
	encoded=$(printf %s "$1" | openssl base64 -A)
	curl -sf -m 120 --data-urlencode user=tester --data-urlencode "pwd=$encoded" \
	    $U/authLogin.cgi | grep -q '<authPassed><!\[CDATA\[1'
}

https()
{
	[ "$(curl -skL -m 60 -o /dev/null -w '%{http_code}' https://127.0.0.1:$https/)" = 200 ]
}

# client ARGUMENT...: smbclient with $vm/auth.  When it has no answer after 45
# seconds, print what Samba waits for: a second try may work and would hide it.
client()
{
	rm -f "$vm/rc"
	{ smbclient "$@" -p $smb -A "$vm/auth" -m SMB3 -t 120 && rc=0 || rc=$?
	  echo $rc > "$vm/rc"; } &
	asked=$!
	i=0 from=$(date +%s)
	until [ -s "$vm/rc" ]; do
		sleep 1
		i=$((i + 1))
		[ $i -eq 45 ] && [ $stuck -lt 4 ] || continue
		stuck=$((stuck + 1))
		{ say "no answer from SMB for 45 s"
		  guest 120 < "$here/smbstate.sh"; } >&3 2>&3 || :
	done
	wait $asked
	[ $i -lt 45 ] ||
	    say "SMB: the end after $(($(date +%s) - from)) s, status $(cat "$vm/rc")" >&3
	return "$(cat "$vm/rc")"
}

# smb PASSWORD: put a file on the share and get it back
smb()
{
	(umask 077; printf 'username=tester\npassword=%s\n' "$1" > "$vm/auth")
	: > "$vm/back"
	client //127.0.0.1/Public \
	    -c "put $vm/data citest; get citest $vm/back; del citest" &&
	    cmp "$vm/data" "$vm/back"
}

services()
{
	until_ok 7200 "login" login "$password"
	if login "$password"x; then
		fail "login with a wrong password"
	fi
	until_ok 3600 "boot finished" booted
	# When it is only that nothing has started the server, go on, to see the
	# rest, and fail at the end.
	in_time 1200 "https" https || {
		guest 300 < "$here/httpsstate.sh" || :
		failed="$failed; https"
		in_time 60 "https, started by hand" https || fail "not in time: https"
	}
	[ $spliced = no ] || splice
	# SMB does not always answer in the VM: that must not hide the rest
	try 1200 "SMB: written and read" smb "$password"
	if smb "$password"x > /dev/null 2>&1; then
		fail "SMB with a wrong password"
	fi
	# this also puts the right password into $vm/auth again, for shares()
	try 600 "SMB: written and read, after a wrong password" smb "$password"
	list
	{ printf "P='%s'\n" "$password"; cat "$here/nfs.sh"; } | guest 3600 ||
	    fail "NFS"
	say "NFS"
	guest 6000 < "$here/sign.sh" || fail "signatures"
	say "signatures"
	guest 600 < "$here/memory.sh" || fail "memory"
}

# The list of the shares comes from samba-dcerpcd, not from smbd.  The one of
# before the restart must not stay, see smb() in old/419/build/scripts.py.
shares()
{
	client -L //127.0.0.1 > "$vm/list" && grep -q Public "$vm/list"
}

list()
{
	try 1200 "SMB: the list of the shares" shares
	echo '/etc/init.d/smb.sh restart > /dev/null 2>&1' | guest 1800 ||
	    fail "smb.sh restart"
	try 600 "SMB: the list, after smb.sh restart" shares
	try 600 "SMB: written and read" smb "$password"
}

# six_times WHAT: put and get the file six times, and print the seconds of each
six_times()
{
	seconds=
	for i in 1 2 3 4 5 6; do
		began=$(date +%s)
		smb "$password" > /dev/null 2>&1 && ok= || ok=" (fails)"
		seconds="$seconds $(($(date +%s) - began))$ok"
	done
	say "SMB six times, $1:$seconds"
	{ printf "P='%s'\n" "$password"; cat "$here/smbself.sh"; } | guest 1200 || :
}

# QTS lets Samba take what a client writes with splice(), and has a switch for
# it.  In the VM an smbd can stay in there and hold the file, with the firmware
# of QNAP as well as with ours, and then most tries fail.  So measure it as QTS
# has it, and go on without it: the rest of the test is about other things.  If
# the NAS itself does this is not known.
splice()
{
	# Samba is started again now and then, some time after the boot
	try 1200 "SMB: written and read, as QTS has it" smb "$password"
	six_times "as QTS has it"
	echo '/sbin/setcfg Samba SPLICE 0; /etc/init.d/smb.sh restart > /dev/null 2>&1' |
	    guest 1800 || fail "smb.sh restart"
	try 1200 "SMB: written and read, without splice" smb "$password"
	six_times "without splice"
	say "from here on Samba has no splice"
	spliced=no
}

# Neither the scripts of rcS run any more, nor services.sh, which hda_monitor
# starts beside them when there is a volume: it writes the settings of NFS and of
# the shares again.
booted()
{
	guest 120 <<-'E'
	quiet()
	{
		[ ! -e /tmp/booting ] &&
		    ! ps w | grep -q '[r]cS\|[s]ervices.sh start\|[i]nit_final'
	}
	quiet && sleep 30 && quiet
	E
}

# the VM ends where the board would reset, then start it again
again()
{
	i=0
	while running; do
		i=$((i + 1))
		[ $i -lt 360 ] || fail "it does not go down"
		sleep 10
	done
	say "down"
	boot
}

restart()
{
	echo '(sleep 2; /sbin/reboot) > /dev/null 2>&1 &' | guest 60
	again
}

sudo apt-get update -q > /dev/null
sudo apt-get install -qy --no-install-recommends qemu-system-arm smbclient \
    > /dev/null
password=$(openssl rand -hex 9)
head -c 5000000 /dev/urandom > "$vm/data"
truncate -s 24G "$vm/d1.img" "$vm/d2.img"
trap 'kill "$(cat "$vm/run")" 2> /dev/null || :' EXIT

boot
until_ok 7200 "the page of the setup" page
setup
until_ok 14400 "the setup is finished" finished
# quick.cgi reboots the NAS when it has said so
again
until_ok 7200 "login" login "$password"
update
restart
until_ok 7200 "login" login "$password"
{ printf "P='%s'\n" "$password"; cat "$here/volume.sh"; } | guest 7200 ||
    fail "the volume"
say "the volume is there"
services
restart
services
http=$PORT smb=$((PORT + 2)) afp=$((PORT + 7)) shell=$((PORT + 9)) \
    sh "$here/../ldap.sh" "$vm" tester "$password" || fail "LDAP"
say "LDAP"
[ -z "$failed" ] || fail "not in time${failed}"
say "all passed"
