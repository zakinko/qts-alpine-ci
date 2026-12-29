# In the VM: why does nobody answer at port 443?  apache_proxys should, and
# stunnel.sh starts it.  Sizes and states only, no key and no address.

apache=/usr/local/apache/bin/apache_proxys
conf=/etc/apache-sys-proxy-ssl.conf
logs=/usr/local/apache/logs

clean()
{
	grep -vE '([0-9]{1,3}\.){3}[0-9]|([0-9a-fA-F]{2}[:-]){5}|serial' | cut -c 1-200
}

echo "== HTTPS, $(cut -d. -f1 /proc/uptime) s after the start"
echo "on: $(/sbin/getcfg Stunnel Enable -d none), port $(/sbin/getcfg Stunnel Port -d 443)"
ls -ld /var/qfunc/stunnel.enable /var/lock/*apache_proxys* /tmp/.no_restart_thttpd \
    $apache $conf /etc/stunnel/* 2> /dev/null | awk '{ print $1, $5, $6, $7, $8, $9 }'
for f in backup.key backup.cert stunnel.pem; do
	echo "$f: $(grep -c '^-----BEGIN' /etc/stunnel/$f) parts"
done
for p in $(cat /var/lock/apache_proxys.pid 2> /dev/null); do
	echo "the pid file has $p: $(cat /proc/$p/comm 2>&1 | tail -n 1)"
done
grep -h apache_proxy /etc/daemon_mgr.conf 2> /dev/null | clean
grep -E '^(Listen|PidFile|Mutex|ErrorLog|SSLCertificate)' $conf | clean
for f in $logs/apache_proxys.log.* /tmp/apache_proxys.log \
    $(sed -n 's/^ErrorLog[[:space:]"]*\([^" ]*\).*/\1/p' $conf); do
	[ -f "$f" ] || continue
	echo "-- the end of $f"
	tail -n 20 "$f" | clean
done
df -k /tmp /var/lock $logs/. | awk '{ print $4, $5, $6 }'

echo "== by hand"
$apache -t -f $conf 2>&1 | tail -n 5 | clean
# the same settings, but with a log: that of QTS goes to /dev/null
sed 's,^ErrorLog.*,ErrorLog /root/https.log,' $conf > /root/https.conf
$apache -k start -f /root/https.conf 2>&1 | tail -n 5 | clean
sleep 10
tail -n 20 /root/https.log | clean
echo "$(pidof apache_proxys | wc -w) of them now"
