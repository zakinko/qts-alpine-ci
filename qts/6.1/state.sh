# In the VM: what it is doing, for a test that has failed.  Names, numbers and
# states only, no contents of files.

echo "up: $(cut -d. -f1 /proc/uptime) s, load: $(cut -d' ' -f1-3 /proc/loadavg)"
grep -E '^(MemTotal|MemAvailable)' /proc/meminfo
echo "== scripts and what they wait for"
for p in /proc/[0-9]*; do
	name=$(cat $p/comm 2> /dev/null) || continue
	arguments=$(tr '\0' '\n' < $p/cmdline 2> /dev/null | sed -n '2,3p' |
	    grep '^/[a-z]*/[A-Za-z0-9_./]*$\|^[a-z]*start$' | tr '\n' ' ')
	[ -n "$arguments" ] || continue
	state=$(sed -n 's/^State:[[:space:]]*\(.\).*/\1/p' $p/status 2> /dev/null)
	parent=$(sed -n 's/^PPid:[[:space:]]*//p' $p/status 2> /dev/null)
	echo "${p#/proc/} < $parent $state $name $arguments"
done | head -n 60
echo "== other programs"
cat /proc/[0-9]*/comm 2> /dev/null | grep -v '/\|^kworker\|^card\|^scsi_' |
    sort | uniq -c | awk '{ printf "%s%s ", $2, ($1 > 1 ? "(" $1 ")" : "") }'
echo
echo "== ports"
awk '$4 == "0A" { print $2 }' /proc/net/tcp /proc/net/tcp6 | sed 's/.*://' |
    sort -u | while read -r port; do printf '%d ' "0x$port"; done
echo
echo "== network, 10.0.2.15 is what QEMU gives"
ip -o -4 addr | awk '{ print $2, ($4 ~ /^10\.0\.2\.|^169\.254\.|^127\./ ? $4 : "another address") }'
ip -4 route | awk '{ print ($1 == "default" ? "default" : "to a network"), $4, $5 }'
iptables -S 2> /dev/null | grep -c DROP
echo "== the web server from inside"
for port in 80 8080 58080; do
	curl -s -m 20 -o /dev/null -w "$port: %{http_code}, %{size_download} bytes after %{time_total} s\n" \
	    "http://127.0.0.1:$port/cgi-bin/quick/quick.cgi?todo=get_apply_status"
done
echo "== segfaults: $(dmesg | grep -c segfault)"
dmesg | sed -n 's/.*\] \([^ ]*\)\[[0-9]*\]: segfault.* in \([^ []*\).*/\1 \2/p' | sort | uniq -c
echo "== disks"
awk 'NR > 2 { print $4, $3 }' /proc/partitions | grep -v '^ram\|^loop' | head -n 30
grep '^md' /proc/mdstat | cut -c 1-80
awk '$1 !~ /^(proc|sysfs|cgroup|none)/ { print $1, $2, $3 }' /proc/mounts | head -n 30
dmesg | grep -iE 'mmc|sdhci|ata[0-9]+: |sd [0-9]|md/raid|ext4-fs' |
    grep -viE 'serial|s/n' | cut -c 1-130 | head -n 30
echo "== packages"
ls -d /mnt/HDA_ROOT /mnt/HDA_ROOT/update_pkg 2>&1
echo "$(ls /mnt/HDA_ROOT/update_pkg/ 2> /dev/null | wc -l) files, installed:" \
    $(ls /mnt/ext/opt 2> /dev/null)
echo "== what the network says"
for f in bootup default ifd err; do
	f=/var/log/network/$f.log
	[ -s $f ] || { echo "$f is empty"; continue; }
	echo "$f, $(wc -l < $f) lines"
	grep -E 'ERROR|WARN|cmd: |[Ff]ail|not found' $f | cut -c 28- |
	    grep -viE '([0-9a-f]{2}[:-]){5}[0-9a-f]{2}|serial|hwsn|uuid|secret' |
	    grep -vE '([0-9]{1,3}\.){3}[0-9]' | sed 's/^[0-9]* //' |
	    cut -c 1-170 | uniq | tail -n 25
done
echo "== the network as it is configured"
grep '^\[' /etc/config/nm.conf | tr '\n' ' '
sed -n '/^\[interface0\]/,/^\[/p' /etc/config/nm.conf |
    grep -E '^(ifname|ifmode|ip4_enable|ip4_type|vswitch_name|is_heartbeat|dedicate|ip|speed|device|subnet_mask) ' | tr '\n' ' '
echo
grep -E 'Do command|dhcl|[Ss]kip|link_up|link_down|eth0|down' /var/log/network/bootup.log |
    cut -c 12-24,28- | grep -viE '([0-9a-f]{2}[:-]){5}[0-9a-f]{2}|serial|hwsn|uuid|secret' |
    grep -v 'get_sname_by\|lock_ex' | sed 's/ [0-9]* DEBUG//' |
    cut -c 1-190 | tail -n 70
ls -l /usr/sbin/dhclient /sbin/dhclient-script /usr/local/bin/nacli 2>&1 |
    awk '{ print $1, $5, $NF }'
cat /sys/class/net/eth0/operstate
d=/root/dhclient
/usr/sbin/dhclient -4 -d -1 -D CLID -cf /etc/dhcp/dhclient.conf \
    -lf $d.leases -pf $d.pid eth0 > $d.out 2>&1 &
pid=$!
sleep 15
kill $pid 2> /dev/null
grep -v 'LPF\|Copyright\|https*:' $d.out | cut -c 1-150 | tail -n 15
ip -o -4 addr show eth0 | awk '{ print "after dhclient:", $4 }'
