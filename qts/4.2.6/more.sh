# more.sh: what test.sh asks of the services after the first update, besides
# reading and writing; to be read with "."
#
# A test that has failed is left in $failed, and the next one goes on.

not()
{
	! "$@"
}

# afp_volume PASSWORD VOLUME: log in, write a file and read it back
afp_volume()
{
	timeout 300 python3 -I "$here/../../old/419/vm/afptest.py" 127.0.0.1 \
	    "$afp" tester "$1" "$2" > "$vm/afp" 2>&1 || :
	grep -o '^login: [-0-9]*$\|came back: [A-Za-z]*\|error [-0-9]*$' "$vm/afp"
	grep -q 'came back: True' "$vm/afp"
}

# AFP is off after the setup, and so are the homes
afp_start()
{
	guest 1200 <<-'E'
	/sbin/setcfg Appletalk Enable TRUE
	/sbin/enable_home_function > /dev/null 2>&1
	/etc/init.d/atalk.sh restart > /dev/null 2>&1
	n=0
	until netstat -ltn | grep -q ':548 '; do
		n=$((n + 1))
		[ $n -lt 60 ] || exit 1
		sleep 5
	done
	E
}

afp_home()
{
	afp_volume "$password" tester || afp_volume "$password" home
}

# The right password, but not an administrator: QTS lets only these in.
ssh_as_tester()
{
	SSHPASS=$password sshpass -e ssh -p "$ssh" -o StrictHostKeyChecking=no \
	    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
	    -o PreferredAuthentications=password -o NumberOfPasswordPrompts=1 \
	    tester@127.0.0.1 true
}

# In the background: if it hangs, the shell of the test has to stay free.
smb_restart()
{
	guest 60 <<-'E'
	(/etc/init.d/smb.sh restart < /dev/null > /dev/null 2>&1 &)
	sleep 3
	E
}

# smb.sh and what it has started: where in the kernel each of them waits
smb_waits()
{
	guest 60 <<-'E'
	below()
	{
		echo "$1 $(cat /proc/$1/comm): $(cat /proc/$1/wchan)"
		for s in /proc/[0-9]*/status; do
			if grep -q "^PPid:[[:space:]]*$1$" $s 2> /dev/null; then
				child=${s#/proc/}
				(below ${child%/status})
			fi
		done
	}
	for p in $(ps w | sed -n 's/^ *\([0-9]*\) .*[s]mb\.sh.*/\1/p'); do
		below $p
	done 2> /dev/null | head -n 25
	E
}

# The log of the connections: a login by SMB has to be in it.
connections()
{
	guest 300 <<-'E'
	/sbin/setcfg System "Write Connection Log" 1
	/sbin/setcfg LOGS SAMBA 1
	/sbin/setcfg global "conn log" yes -f /etc/config/smb.conf
	kill -HUP $(pidof qLogEngined) $(pidof smbd)
	E
	smb "$password" > /dev/null 2>&1
	cat > "$vm/connections" <<-'E'
	n=$(/sbin/conn_log_tool -v -q 2> /dev/null | grep -c tester)
	echo "$n lines about tester"
	[ "$n" -gt 0 ]
	E
	within 120 "the log has the connection" guest 60 < "$vm/connections"
}

tools()
{
	guest 300 <<-'E'
	status=0
	bad()
	{
		echo "$*"
		status=1
	}
	d=$(mktemp -d /share/Public/citest.XXXXXX) || exit 1
	echo x > $d/f
	getfacl $d/f 2> /dev/null | grep -q '^user::rw' || bad "getfacl"
	# QTS mounts the volume without ACL, and then its own setfacl fails too
	if why=$(setfacl -m u:guest:r $d/f 2>&1); then
		getfacl $d/f 2> /dev/null | grep -q '^user:guest:r--' || bad "the ACL"
	else
		case $why in
		*"not supported"*|*"Not supported"*) echo "no ACL on this volume" ;;
		*) bad "setfacl" ;;
		esac
	fi
	rm -r $d
	# a slow pipe, as the installers of the apps read it
	n=$( (printf ab; sleep 1; printf cd) | dd bs=4 count=1 2> /dev/null | wc -c)
	[ $n = 4 ] || bad "dd: $n bytes of 4"
	links=$(find /bin /sbin /usr/bin /usr/sbin /alp -type l 2> /dev/null |
	    while read -r l; do [ -e "$l" ] || echo "$l"; done | wc -l)
	echo "$links links to nothing"
	exit $status
	E
}

# The first copy of the system on the boot disk gets a wrong byte, so the next
# start has to take the second one.
spoil()
{
	guest 300 <<-'E'
	mkdir -p /mnt/copy && mount /dev/sdx2 /mnt/copy || exit 1
	printf X | dd of=/mnt/copy/boot/rootfs2.bz bs=1 seek=1000000 conv=notrunc 2> /dev/null
	umount /mnt/copy
	E
}

# It was the second one: later in the same start QTS sees that the first is bad,
# writes it again from the second and says so in the log of the system.
second_copy()
{
	guest 300 <<-'E'
	mkdir -p /mnt/copy && mount -o ro /dev/sdx2 /mnt/copy || exit 1
	is=$(/sbin/cksum /mnt/copy/boot/rootfs2.bz | cut -d' ' -f1)
	wanted=$(cut -d' ' -f1 /mnt/copy/boot/rootfs2.bz.cksum)
	umount /mnt/copy
	n=$(/sbin/log_tool -qv 2> /dev/null | grep -c 'first boot area')
	[ "$is" = "$wanted" ] && good=yes || good=no
	echo "the first copy is good: $good, lines about it in the log: $n"
	[ $good = no ] || [ "$n" -gt 0 ]
	E
}

# without disks everything is on the ramdisk
ramdisk()
{
	guest 60 <<-'E'
	df -k / | awk 'NR > 1 { print "without disks: / used", $5, "free", $4, "KB" }'
	E
}

more()
{
	failed=
	try 60 "getfacl, setfacl and dd" tools
	cat "$vm/last"
	try 60 "an administrator only may use SSH" not ssh_as_tester
	try 1200 "AFP is on" afp_start
	try 120 "AFP: written and read" afp_volume "$password" Public
	try 60 "AFP: not with a wrong password" not afp_volume "${password}x" Public
	try 120 "AFP: the home" afp_home
	try 60 "SMB is restarted" smb_restart
	within 900 "smb.sh has ended" settled || {
		failed="$failed; smb.sh does not end"
		smb_waits || :
	}
	# the last login was one with a wrong password; the list takes the one of smb
	try 300 "SMB: written and read after that" smb "$password"
	try 300 "SMB: the list of the shares after that" shares
	connections || failed="$failed; the log of the connections"
	http=$http smb=$smb afp=$afp ftp=$ftp shell=$shell \
	    sh "$here/../ldap.sh" "$vm" admin admin || failed="$failed; LDAP"
	[ -z "$failed" ] || fail "$failed"
	say "AFP, LDAP and the rest"
}
