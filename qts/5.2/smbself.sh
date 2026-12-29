# In the VM: the same six times as test.sh, but from the NAS to itself, without
# the network of QEMU.  test.sh puts the password in front, in $P.

c=/usr/local/samba/bin/smbclient
[ -x $c ] || { echo "no smbclient in the NAS"; exit 0; }
umask 077
mkdir -p /root/smb
cd /root/smb || exit 1
printf 'username=tester\npassword=%s\n' "$P" > auth
dd if=/dev/urandom of=data bs=100000 count=50 2> /dev/null
seconds=
for i in 1 2 3 4 5 6; do
	from=$(date +%s)
	rm -f back
	$c //127.0.0.1/Public -A auth -m SMB3 -t 120 \
	    -c "put data citest2; get citest2 back; del citest2" > out 2>&1 &&
	    cmp data back && ok= || ok=" (fails)"
	seconds="$seconds $(($(date +%s) - from))$ok"
done
echo "SMB six times, from the NAS to itself:$seconds"
grep -o 'NT_STATUS_[A-Z_]*' out | sort | uniq -c
cd /
rm -rf /root/smb
