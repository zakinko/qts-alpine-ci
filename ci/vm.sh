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

# last: what the command of until_ok said last, names of errors only
last()
{
	grep -o 'NT_STATUS_[A-Z_]*\|curl: ([0-9]*)\|Login failed\|[Cc]onnection [a-z ]*\|[Pp]ermission denied\|access denied\|timed out' \
	    "$vm/last" | sort | uniq -c
}

# within SECONDS WHAT COMMAND...: 1 if the command has not worked by then
within()
{
	limit=$(($(date +%s) + $1)) what=$2
	shift 2
	until "$@" > "$vm/last" 2>&1; do
		running || fail "the VM has gone while waiting for: $what"
		[ "$(date +%s)" -lt $limit ] || { last; return 1; }
		sleep 10
	done
	say "$what"
}

# until_ok SECONDS WHAT COMMAND...
until_ok()
{
	within "$@" || fail "not in time: $what"
}

# try SECONDS WHAT COMMAND...: the same, but go on and leave it in $failed, so
# that one run shows everything
try()
{
	within "$@" && return
	say "FAILED, going on: $what"
	failed="${failed:+$failed; }$what"
}

# down SECONDS COMMAND: a command that ends the VM
down()
{
	echo "(sleep 2; $2) > /dev/null 2>&1 &" | guest 60
	limit=$(($(date +%s) + $1))
	while running; do
		# a kernel that cannot switch the power off stops here
		if grep -q 'System halted\.' "$vm/console.log"; then
			kill "$(cat "$vm/pid")" 2> /dev/null || :
		fi
		[ "$(date +%s)" -lt $limit ] || fail "it does not go down"
		sleep 5
	done
	say "down by $2"
}
