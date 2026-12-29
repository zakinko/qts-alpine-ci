# In the VM, while a client of SMB gets no answer: what Samba and those that it
# asks wait for.  Names, numbers and states only.

echo "up: $(cut -d. -f1 /proc/uptime) s, load: $(cut -d' ' -f1-3 /proc/loadavg)"
grep '^MemAvailable' /proc/meminfo
echo "== pid < parent, state, ticks of the CPU, name: where in the kernel, what it holds"
for p in /proc/[0-9]*; do
	name=$(cat $p/comm 2> /dev/null) || continue
	case $name in
	*smb*|nmbd|winbind*|wb*|samba*|rpcd_*|nscd|nslcd|cleanupd|lpqd) ;;
	*) continue ;;
	esac
	state=$(sed -n 's/^State:[[:space:]]*\(.\).*/\1/p' $p/status 2> /dev/null)
	parent=$(sed -n 's/^PPid:[[:space:]]*//p' $p/status 2> /dev/null)
	ticks=$(sed 's/.*) //' $p/stat 2> /dev/null | awk '{ print $12 + $13 }')
	call=$(cut -d' ' -f1,2 $p/syscall 2> /dev/null)
	echo "${p#/proc/} < $parent $state $ticks $name: $(cat $p/wchan 2> /dev/null) $call," \
	    "$(ls $p/fd 2> /dev/null | wc -l) files"
done
# the queues grow when nobody reads, and stay at 0 when nothing arrives
echo "== the connections of clients: state, bytes to send and to read, twice"
for i in 1 2; do
	awk '$2 ~ /:01BD$/ && $4 != "0A" { print $4, $5 }' /proc/net/tcp /proc/net/tcp6
	sleep 2
done
# When this makes the client go on, a packet or an interrupt had been lost.
net()
{
	echo "$1: $(cat /sys/class/net/eth0/statistics/rx_packets) packets in," \
	    "$(cat /sys/class/net/eth0/statistics/tx_packets) out," \
	    "$(awk '/eth0/ { n += $2 } END { print n + 0 }' /proc/interrupts) interrupts"
	# what was thrown away, by the card or by TCP; only what is not 0
	(cd /sys/class/net/eth0/statistics && grep -v ':0$' /dev/null [rt]x_*err* [rt]x_drop*)
	awk '$1 == name { for (i = 2; i <= NF; i++)
		if ($i != 0 && key[i] ~ /Err|Csum|Retrans|OFO|Drop|Lost|DupAcks|Prune|Collaps|PAWS|Timeouts/)
			printf "%s %s, ", key[i], $i }
	    { name = $1; for (i = 2; i <= NF; i++) key[i] = $i }
	    END { print "" }' /proc/net/snmp /proc/net/netstat
}
net "before a ping"
ping -c 3 10.0.2.2 2> /dev/null | grep -o '[0-9]* packets received'
net "after a ping"
awk '$2 ~ /:01BD$/ && $4 != "0A" { print $4, $5 }' /proc/net/tcp /proc/net/tcp6
echo "min receivefile size: $(/sbin/getcfg global 'min receivefile size' -d none -f /etc/config/smb.conf)"
echo "== the scripts of Samba and of the users"
ps w | grep -o '[/]etc/init.d/[a-z0-9_]*\.sh [a-z_]*\|[s]amba4\.sh [a-z_]*' | sort | uniq -c
grep -E '^(passwd|group|hosts):' /etc/nsswitch.conf
ls /var/run/nscd 2> /dev/null
echo "== connections to 445, by the state (01 is open, 08 is closed by the client)"
awk '$2 ~ /:01BD$/ { print $4 }' /proc/net/tcp /proc/net/tcp6 | sort | uniq -c
