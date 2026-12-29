# In the VM: share a directory by NFS and use it from there, version 3 and 4.
# test.sh puts the password in front, in $P.

B=http://127.0.0.1:8080/cgi-bin
share=citest
dir=/share/CACHEDEV1_DATA/$share
umask 077
mkdir -p /root/nfs/m /tmp/.qcli
cd /root/nfs || exit 1

printf %s "$P" | openssl base64 -A > pw
# While the boot goes on, a login may fail just after one that has worked.
i=0
until sid=$(curl -s -m 60 --data-urlencode user=tester --data-urlencode pwd@pw \
    $B/authLogin.cgi | sed -n 's/.*<authSid><!\[CDATA\[\([^]]*\).*/\1/p')
    [ -n "$sid" ]; do
	i=$((i + 1))
	[ $i -lt 30 ] || { : > pw; echo "no login"; exit 1; }
	sleep 10
done
: > pw

# what QTS says of the volumes, without the lines that may have a serial number
volumes()
{
	echo "== the volumes, $(cut -d. -f1 /proc/uptime) s after the start"
	qcli_volume -i sid="$sid" 2>&1 | sed "s/$sid/SID/g" |
	    grep -vi 'serial\|uuid' | head -n 20 | cut -c 1-160
	grep '^\[' /etc/volume.conf
	grep -c ' /share/CACHEDEV1_DATA ' /proc/mounts
}

shared()
{
	[ -n "$(/sbin/getcfg $share path -f /etc/config/smb.conf)" ]
}

# The status of qcli_sharedfolder is lost in the pipe, so look for the share.
# After a restart of the NAS it is there already.
i=0
until shared; do
	qcli_sharedfolder -s sharename=$share volumeID=1 sid="$sid" |
	    sed "s/$sid/SID/g"
	shared && break
	[ $i -ne 0 ] || volumes
	i=$((i + 1))
	[ $i -lt 20 ] || { volumes; echo "no share"; exit 1; }
	sleep 15
done
[ $i -eq 0 ] || echo "the share is there after $i failures"
qcli_sharedfolder -N sharename=$share Access=Enabled HostIP='*' Permission=rw \
    Squash=no_root_squash sid="$sid" | sed "s/$sid/SID/g"
# qcli of 5.2 knows no versions but 4, so this asks as the page does
curl -s -o /dev/null -m 600 "$B/net/networkRequest.cgi?subfunc=nfs_srv&apply=1&chk_nfsserver=1&chk_nfsserver_v3=1&chk_nfsserver_v4=1&chk_nfsserver_v41=1&sid=$sid"
for key in Enable_NFS Enable_V3 Enable_V40 Enable_V41; do
	[ "$(/sbin/getcfg NFS $key -u -d none)" = TRUE ] || echo "NFS: $key is not on"
done
dd if=/dev/urandom of=data bs=100000 count=50 2> /dev/null
[ "$(stat -c %s data)" -eq 5000000 ] || exit 1

# the first writes with version 4 wait for the grace period of 90 seconds
try()
{
	/sbin/mount.nfs 127.0.0.1:/$share /root/nfs/m \
	    -o rw,vers=$1,soft,timeo=300,retrans=3 2> err || return 1
	grep ' /root/nfs/m ' /proc/mounts | grep -o 'vers=[0-9.]*'
	cp data m/f.$1 && cmp data m/f.$1 && cmp data $dir/f.$1
	rc=$?
	umount /root/nfs/m
	return $rc
}

# What the kernel has asked rpc.mountd and rpc.idmapd, and what they said, while
# a mount with version $1 waits.  A line with "#" has no answer or an old one.
# There are the names of the test and 127.0.0.1 in it, and no other address.
waiting()
{
	echo "== while it waits for a mount with $1"
	/sbin/mount.nfs 127.0.0.1:/$share /root/nfs/m \
	    -o rw,vers=$1,soft,timeo=300,retrans=3 2> err &
	pid=$!
	sleep 25
	grep -E '^(rpc|proc4|proc4ops)' /proc/net/rpc/nfsd | cut -d' ' -f1-12
	for p in /proc/[0-9]*; do
		case $(cat $p/comm 2> /dev/null) in
		nfsd|nfsd4*|lockd|mount.nfs*|rpc.*|nfsv4*|kworker*nfs*)
			echo "$(cat $p/comm) $(cat $p/wchan)" ;;
		esac
	done | sort | uniq -c
	for c in auth.unix.ip nfsd.export nfsd.fh nfs4.idtoname nfs4.nametoid; do
		echo "-- $c"
		grep -E "127\.0\.0\.1|$share|NFSv=4|^#|localdomain|root|admin" \
		    /proc/net/rpc/$c/content | head -n 12 | cut -c 1-200
	done
	wait $pid && { echo "it was mounted"; umount /root/nfs/m; }
	cat err
}

# the same with an rpc.idmapd that says what it does
idmapd()
{
	kill $(pidof rpc.idmapd)
	sleep 1
	/usr/sbin/rpc.idmapd -f -vvv > idmapd.log 2>&1 &
	idmapd=$!
	sleep 5
	waiting $1
	kill $idmapd
	echo "-- rpc.idmapd"
	head -n 30 idmapd.log | cut -c 1-160
	/usr/sbin/rpc.idmapd
}

status=0
tries=6
for v in 3 4; do
	i=0
	until try $v; do
		i=$((i + 1))
		[ $i -lt $tries ] || { echo "NFS $v fails: $(cat err)"; status=1; break; }
		sleep 25
	done
	[ $i -ge $tries ] || echo "NFS $v: written and read"
done
# What rpc.mountd has answered: the same directory with the two fsids of QTS.
for c in nfsd.export nfsd.fh; do
	echo "-- $c"
	grep -E "$share|NFSv=4|^#" /proc/net/rpc/$c/content | head -n 12 | cut -c 1-200
done
if [ $status != 0 ]; then
	echo "== what the server has"
	for key in Enable_NFS Enable_V3 Enable_V40 Enable_V41 Enable_V42; do
		echo "$key: $(/sbin/getcfg NFS $key -d none)"
	done
	cat /proc/fs/nfsd/versions /proc/fs/nfsd/threads
	grep -E "NFSv=4|$share" /etc/exports
	echo "name_to_handle_at in the kernel: $(grep -c ' [Tt] sys_name_to_handle_at$' /proc/kallsyms)"
	for v in 4 4.0 4.1; do waiting $v; done
	idmapd 4
	dmesg | grep -i 'nfs\|rpc' | grep -vE '([0-9]{1,3}\.){3}' | tail -n 12 | cut -c 1-160
	for name in rpc.mountd rpc.idmapd rpc.statd portmap; do
		echo "$name: $(pidof $name | wc -w) of them"
	done
fi
exit $status
