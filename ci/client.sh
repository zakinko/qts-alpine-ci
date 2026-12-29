# client.sh: what the pages and the servers of QTS 4 are asked for, for a test.sh,
# to be read with "." after vm.sh
#
# The test has set $http, $https, $smb, $web, $ftp, $ssh, $nfs and $mountd, the
# ports of this machine that lead to those servers of the NAS.

U=http://127.0.0.1:$http/cgi-bin
password=$(openssl rand -hex 9)
head -c "${size:-20000000}" /dev/urandom > "$vm/data"

# quick TODO [DATA]: what the page of the first setup asks for
quick()
{
	curl -sf -m 300 ${2:+-d "$2"} "$U/quick/quick.cgi?todo=$1"
}

apply()
{
	quick "$@" | grep -qi 'success' || fail "$1"
}

page()
{
	quick get_mode | grep -q .
}

finished()
{
	quick get_apply_status | grep -qi finish
}

# setup RAID DISKS: what the page of the first setup sends
setup()
{
	quick get_diskinfo > /dev/null
	apply set_mode 'mode=advanced'
	apply set_serverinfo 'SERVER_NAME=CITEST&HOMEFEATURE=no'
	apply set_password 'NO_CHANGE=YES'
	apply set_timeinfo "$(date '+time_mode=2&YEAR=%Y&MONTH=%-m&DAY=%-d&HOUR=%-H&MINUTE=%-M&SECOND=%-S&TIMEZONE=32')"
	apply set_networkinfo 'LAN_USAGE=DHCP'
	apply set_serviceinfo 'Samba_func=1&WebFileManager_func=1&FTP_func=1&NFS_func=1&Qweb_func=1&mysql_func=1'
	apply set_diskinfo "select_mode=$1&select_disk=$2&FileSystem=EXT4&sEncrypt=no"
	quick do_quick > /dev/null || :
	say "the setup has started"
}

# login USER PASSWORD: the login of the web page, prints what it is known by
login()
{
	encoded=$(printf %s "$2" | openssl base64 -A)
	curl -sf -m 120 --data-urlencode "user=$1" --data-urlencode "pwd=$encoded" \
	    $U/authLogin.cgi | tr -d '\n' |
	    sed -n 's/.*<authPassed><!\[CDATA\[1.*/&/;T;s/.*<authSid><!\[CDATA\[\([^]]*\).*/\1/p' |
	    grep .
}

# new_user VOLUME: the page for a new user, "tester", who gets the right to
# write to Public: in QTS 4.2.6 that share has "everyone" in its read list.
new_user()
{
	sid=$(login admin admin) || fail "login"
	encoded=$(printf %s "$password" | openssl base64 -A)
	curl -sf -m 300 -o /dev/null --data-urlencode "a_passwd=$encoded" \
	    -d "a_username=tester&a_email=&a_description=&email=&ps=&sid=$sid" \
	    -d 'set_application_privilege=1&AFP=1&FTP=1&SAMBA=1&WEBDAV=1&WFM=1' \
	    -d 'rd_share_len=0&rw_share_len=1&rw_share0=Public&no_share_len=0&gp_len=1&gp0=everyone' \
	    -d 'hidden=no&oplocks=1&create_priv=0&comment=&recursive=1' \
	    -d "vol_no=$1" \
	    -d 'send_mail=0&recycle_bin=0&recycle_bin_administrators_only=0&quota_type=custom' \
	    "$U/wizReq.cgi?wiz_func=user_create&action=add_user" || fail "a new user"
	login tester "$password" > /dev/null || fail "login of the new user"
	say "a new user"
}

https()
{
	[ "$(curl -skL -m 60 -o /dev/null -w '%{http_code}' https://127.0.0.1:$https/)" = 200 ]
}

web()
{
	[ "$(curl -sL -m 60 -o /dev/null -w '%{http_code}' http://127.0.0.1:$web/)" = 200 ]
}

# smb PASSWORD: put a file on the share and get it back
smb()
{
	(umask 077; printf 'username=tester\npassword=%s\n' "$1" > "$vm/auth")
	: > "$vm/back"
	smbclient //127.0.0.1/Public -p $smb -A "$vm/auth" -m SMB3 -t 120 \
	    -c "put $vm/data citest; get citest $vm/back; del citest" &&
	    cmp "$vm/data" "$vm/back"
}

shares()
{
	smbclient -L //127.0.0.1 -p $smb -A "$vm/auth" -m SMB3 -t 120 | grep -q Public
}

# ftp PASSWORD: the same by FTP, active, because the NAS reaches this machine
ftp()
{
	(umask 077; cat > "$vm/lftp" <<-E
	set net:max-retries 1; set net:timeout 60; set cmd:fail-exit yes
	set ftp:ssl-allow no; set ftp:passive-mode no; set ftp:port-ipv4 10.0.2.2
	open -p $ftp -u tester,$1 127.0.0.1
	put $vm/data -o Public/citest
	get Public/citest -o $vm/back
	rm Public/citest
	E
	)
	rm -f "$vm/back"
	lftp -f "$vm/lftp" && cmp "$vm/data" "$vm/back"
}

# nfs: the same by NFS 3
nfs()
{
	mkdir -p "$vm/mnt"
	sudo mount -t nfs -o "vers=3,proto=tcp,port=$nfs,mountproto=tcp,mountport=$mountd,nolock,soft,timeo=300,retrans=2" \
	    127.0.0.1:/Public "$vm/mnt" || return 1
	sudo cp "$vm/data" "$vm/mnt/citest" && sudo cmp "$vm/data" "$vm/mnt/citest" &&
	    sudo rm "$vm/mnt/citest"
	rc=$?
	sudo umount "$vm/mnt"
	return $rc
}

ssh()
{
	remote "$1" true
}

# remote PASSWORD COMMAND: as admin
remote()
{
	SSHPASS=$1 sshpass -e ssh -p $ssh -o StrictHostKeyChecking=no \
	    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=60 \
	    admin@127.0.0.1 "$2"
}

# refused COMMAND: with a wrong password
refused()
{
	if "$@" "${password}x" > /dev/null 2>&1; then
		fail "$* with a wrong password"
	fi
}
