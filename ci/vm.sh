# vm.sh: functions for a test.sh, to be read with "."
#
# The test has set $here, its directory, $vm, the directory of the VM, and
# $shell, the port of the shell in the VM.  $vm/pid has the number of QEMU,
# $vm/console.log what the kernel says and $vm/qemu.log what QEMU says.

start=$(date +%s)

say()
{
	printf '%5d s  %s\n' $(($(date +%s) - start)) "$*"
}

# what QEMU and the kernel said last, without the lines that have an address or
# a serial number
console()
{
	tail -n 10 "$vm/qemu.log" | cut -c 1-200
	tr -d '\r' < "$vm/console.log" |
	    grep -aviE '([0-9a-f]{2}[:-]){5}[0-9a-f]{2}|([0-9]{1,3}\.){3}[0-9]|serial|s/n|hwsn|uuid' |
	    tail -n 25 | cut -c 1-160
}

fail()
{
	say "FAILED: $*"
	console
	! running || guest 300 < "$here/../doing.sh" || :
	exit 1
}

running()
{
	kill -0 "$(cat "$vm/pid")" 2> /dev/null
}

# guest SECONDS < SCRIPT: run it in the VM
guest()
{
	python3 -I "$here/../guest.py" "$shell" "$1"
}

# until_ok SECONDS WHAT COMMAND...
until_ok()
{
	limit=$(($(date +%s) + $1)) what=$2
	shift 2
	until "$@" > /dev/null 2>&1; do
		running || fail "the VM has gone while waiting for: $what"
		[ "$(date +%s)" -lt $limit ] || fail "not in time: $what"
		sleep 10
	done
	say "$what"
}

# down SECONDS COMMAND: a command that ends the VM
down()
{
	echo "(sleep 2; $2) > /dev/null 2>&1 &" | guest 60
	limit=$(($(date +%s) + $1))
	while running; do
		[ "$(date +%s)" -lt $limit ] || fail "it does not go down"
		sleep 5
	done
	say "down by $2"
}
