# In the VM: are the servers there, are they the ones of Alpine, and has nothing
# crashed.

status=0
afp=$(/sbin/getcfg Appletalk Enable -u -d TRUE)
for name in smbd nmbd winbindd proftpd sshd rpc.mountd afpd apache mysqld avahi-daemon; do
	pids=$(pidof $name)
	libc=
	# one that has just started, or is about to end, has neither
	for pid in $pids; do
		if grep -q /ld-musl /proc/$pid/maps 2> /dev/null; then
			libc=musl
		elif grep -q '/ld-' /proc/$pid/maps 2> /dev/null; then
			libc=glibc
		else
			continue
		fi
		break
	done
	echo "$name: ${libc:-not there}"
	case $name:$libc in
	winbindd: | mysqld:* | *:musl) ;;
	afpd:) [ "$afp" = FALSE ] || [ ! -d /alp/bin ] || status=1 ;;
	*) [ ! -d /alp/bin ] || status=1 ;;
	esac
done
df -k / /mnt/ext | awk 'NR > 1 { print $6, "used", $5 }'
n=$(dmesg | grep -c 'segfault\|general protection\|invalid opcode\|unhandled page fault')
echo "$n crashes"
dmesg | sed -n 's/.*\] \([^ ]*\)\[[0-9]*\][: ].*\(segfault\|general protection\|invalid opcode\|unhandled page fault\).* in \([^ []*\).*/\1 \2 \3/p' |
    sort | uniq -c
[ $n = 0 ] || status=1
exit $status
