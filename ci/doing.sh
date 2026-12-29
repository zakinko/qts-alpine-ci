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
echo "== SMB and the user of the test"
sed -n 's/^[[:space:]]*\([a-z ]* protocol *=.*\)/\1/p' /etc/config/smb.conf
sed -n '/^\[Public\]/,/^\[[^P]/p' /etc/config/smb.conf |
    grep -i '^ *\(valid users\|invalid users\|read list\|write list\|read only\|writable\)'
grep -c '^tester:' /etc/passwd /etc/config/smbpasswd
uid=$(sed -n 's/^tester:[^:]*:\([0-9]*\):.*/\1/p' /etc/passwd)
if [ -n "$uid" ]; then
	/sbin/appriv -C -u $uid -S1 > /dev/null 2>&1
	echo "may use SMB: $? (0 is yes)"
fi
echo "== FTP"
echo "on: $(/sbin/getcfg FTP Enable -u -d FALSE)"
if ! pidof proftpd > /dev/null; then
	/usr/local/sbin/proftpd -t 2>&1 | grep -i 'error\|fatal\|not found' |
	    cut -c1-160 | head -n 5
fi
if ! pidof nmbd > /dev/null; then
	echo "== nmbd is not there, the end of its log"
	tail -n 12 /var/log/log.nmbd | cut -c1-160
fi
