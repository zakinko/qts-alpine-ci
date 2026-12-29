# In the VM: share a directory by NFS and use it from there, version 3 and 4.
# test.sh puts the password in front, in $P.

B=http://127.0.0.1:8080/cgi-bin
share=citest
dir=/share/CACHEDEV1_DATA/$share
umask 077
mkdir -p /root/nfs/m /tmp/.qcli
cd /root/nfs || exit 1

printf %s "$P" | openssl base64 -A > pw
sid=$(curl -s -m 60 --data-urlencode user=tester --data-urlencode pwd@pw \
    $B/authLogin.cgi | sed -n 's/.*<authSid><!\[CDATA\[\([^]]*\).*/\1/p')
: > pw
[ -n "$sid" ] || { echo "no login"; exit 1; }

qcli_sharedfolder -s sharename=$share volumeID=1 sid="$sid" > /dev/null
qcli_sharedfolder -N sharename=$share Access=Enabled HostIP='*' Permission=rw \
    Squash=no_root_squash sid="$sid" > /dev/null
qcli_networkservice -n nfsServerEnabled=Enabled nfsServerEnabledV3=Enabled \
    nfsServerEnabledV4=Enabled nfsServerEnabledV41=Enabled sid="$sid" > /dev/null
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

status=0
for v in 3 4; do
	i=0
	until try $v; do
		i=$((i + 1))
		[ $i -lt 20 ] || { echo "NFS $v fails: $(cat err)"; status=1; break; }
		sleep 10
	done
	[ $i -ge 20 ] || echo "NFS $v: written and read"
done
if [ $status != 0 ]; then
	echo "== what the server has"
	for key in Enable_NFS Enable_V3 Enable_V40 Enable_V41 Enable_V42; do
		echo "$key: $(/sbin/getcfg NFS $key -d none)"
	done
	cat /proc/fs/nfsd/versions /proc/fs/nfsd/threads
	grep -o "^\"*/share[^ ]*$share\"*.*" /etc/exports
	pidof rpc.mountd nfsd rpcbind portmap
fi
exit $status
