# In the VM: make a volume of both disks, and wait for its shared folders.
# test.sh puts the password in front, in $P.

B=http://127.0.0.1:8080/cgi-bin
umask 077
mkdir -p /root/volume /tmp/.qcli
cd /root/volume || exit 1

# While the boot goes on, a login may fail just after one that has worked.
printf %s "$P" | openssl base64 -A > pw
i=0
until sid=$(curl -s -m 120 --data-urlencode user=tester --data-urlencode pwd@pw \
    $B/authLogin.cgi | sed -n 's/.*<authSid><!\[CDATA\[\([^]]*\).*/\1/p')
    [ -n "$sid" ]; do
	i=$((i + 1))
	[ $i -lt 60 ] || { : > pw; echo "no login"; exit 1; }
	sleep 10
done
: > pw

qcli_volume -c lv_type=3 diskID=00000001,00000002 raidLevel=1 SSDCache=no \
    Alias=citest encrypt=no Threshold=10 sid="$sid" | sed "s/$sid/SID/g"

i=0
until grep -q ' /share/CACHEDEV1_DATA ' /proc/mounts && [ -d /share/Public/ ]; do
	i=$((i + 1))
	[ $i -lt 600 ] || { echo "no volume"; cat /proc/mdstat; exit 1; }
	sleep 10
done
df -k /share/CACHEDEV1_DATA | tail -n 1
# to compare with, when a later step does not find the volume
qcli_volume -i sid="$sid" 2>&1 | sed "s/$sid/SID/g" |
    grep -vi 'serial\|uuid' | head -n 20 | cut -c 1-160
grep '^\[' /etc/volume.conf
exit 0
