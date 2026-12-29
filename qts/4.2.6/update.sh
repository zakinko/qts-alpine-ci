# In the VM: get the file for the update and give it to QTS.  test.sh puts the
# place in front, in $url.

grep -q ' /share/MD0_DATA ' /proc/mounts || { echo "no volume"; cat /proc/mdstat; exit 1; }
mkdir -p /mnt/HDA_ROOT/update
rm -rf /mnt/update
ln -s /mnt/HDA_ROOT/update /mnt/update
cd /mnt/update || exit 1
wget -q -O citest.img $url/update.img || { echo "no file"; df -k /mnt/HDA_ROOT; exit 1; }
wget -q -O /tmp/parts $url/parts || exit 1
cd /
/etc/init.d/update.sh /mnt/update/citest.img > /tmp/citest.log 2>&1
rc=$?
echo "update.sh: $rc, $(cat /tmp/update_process)"

# both copies of the system have to be what is in the update
status=0
mkdir -p /tmp/citest
for part in /dev/sdx2 /dev/sdx3; do
	mount -t ext2 -o ro $part /tmp/citest || { echo "$part: no mount"; status=1; continue; }
	# in the official one, a name comes with the path it was built in
	while read -r sum size name; do
		name=${name##*/}
		set -- $(/sbin/cksum /tmp/citest/boot/$name)
		[ "$1 $2" = "$sum $size" ] || { echo "$part: $name is wrong"; status=1; }
	done < /tmp/parts
	df -k /tmp/citest | tail -n 1
	umount /tmp/citest
done
[ $rc = 0 ] || status=1
# the first setup leaves FTP off, with the firmware of QNAP too
/sbin/setcfg FTP Enable TRUE
[ $status = 0 ] || grep -i 'error\|fail\|update' /tmp/citest.log | cut -c 1-160 | tail -n 20
sync
exit $status
