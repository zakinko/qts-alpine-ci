#!/bin/sh
#
# ldap.sh W USER PASSWORD: the users of an LDAP server
#
# On the runner, called by test.sh with the NAS running.  USER is an
# administrator.  $http, $smb, $afp and $shell are the ports of this machine
# that lead to the page, SMB, AFP and the shell of the NAS; with $ftp the test
# has FTP in it too.  slapd runs here, and
# the NAS reaches it as 10.0.2.2.  The NAS is told with the request of the page
# "domain security".  Then: does the NAS know the users, and do SMB, AFP
# and FTP take the right password and no other?  At the end LDAP is switched off again.

set -eu
here=$(cd "$(dirname "$0")" && pwd)
W=$1 user=$2 password=$3
U=http://127.0.0.1:$http/cgi-bin
B=dc=q,dc=test
out=$W/ldap
export LDAPTLS_REQCERT=never

fail()
{
	echo "LDAP: $*"
	exit 1
}

guest()
{
	python3 -I "$here/guest.py" "$shell" "$1"
}

# known USER: does the NAS know it?  The id of the firmware asks libnss_ldap,
# the one of Alpine asks nscd, and that asks nslcd.
known()
{
	echo "id $1 > /dev/null 2>&1" | guest 300
}

# wait_for WHAT COMMAND...
wait_for()
{
	what=$1 i=0
	shift
	until "$@"; do
		i=$((i + 1))
		[ $i -lt 120 ] || fail "not in time: $what"
		sleep 10
	done
}

# The request can take longer than Apache waits for it.
request()
{
	encoded=$(printf %s "$password" | openssl base64 -A)
	sid=$(curl -s -m 300 --data-urlencode "user=$user" \
	    --data-urlencode "pwd=$encoded" $U/authLogin.cgi | tr -d '\n' |
	    sed -n 's/.*<authSid><!\[CDATA\[\([a-z0-9]*\)\].*/\1/p')
	[ -n "$sid" ] || fail "no login"
	option=$1
	shift
	curl -s -o /dev/null -m 1800 "$@" \
	    "$U/priv/privRequest.cgi?subfunc=ldap&option=$option&apply=1&sid=$sid" || :
	wait_for "the end of the request" idle
}

idle()
{
	echo '! pidof privRequest.cgi > /dev/null' | guest 300
}

# A guest cannot sign.  So this does not take "map to guest" for a login.
smb_login()
{
	(umask 077; printf 'username=%s\npassword=%s\n' "$1" "$2" > "$out/auth")
	smbclient '//127.0.0.1/IPC$' -p "$smb" -A "$out/auth" -m SMB3 -t 120 \
	    --client-protection=sign -c quit > "$out/smb" 2>&1
}

afp_login()
{
	timeout 300 python3 -I "$here/../old/419/vm/afptest.py" 127.0.0.1 \
	    "$afp" "$1" "$2" Public > "$out/afp" 2>&1 || :
	grep -q '^login: 0$' "$out/afp"
}

ftp_login()
{
	[ -n "${ftp:-}" ] || return 0
	timeout 300 python3 -I -c 'import ftplib, sys
f = ftplib.FTP()
f.connect("127.0.0.1", int(sys.argv[1]), 250)
f.login(sys.argv[2], sys.argv[3])' "$ftp" "$1" "$2" > "$out/ftp" 2>&1
}

# all_take USER PASSWORD
all_take()
{
	smb_login "$1" "$2" || fail "SMB: $1"
	afp_login "$1" "$2" || fail "AFP: $1"
	ftp_login "$1" "$2" || fail "FTP: $1"
}

unit()
{
	printf 'dn: ou=%s,%s\nobjectClass: organizationalUnit\nou: %s\n\n' "$1" "$B" "$1"
}

# person NAME UID PASSWORD: the hash is MD4 of the password in UTF-16
person()
{
	nt=$(printf %s "$3" | iconv -t UTF-16LE |
	    openssl dgst -provider legacy -provider default -md4 -r |
	    cut -c1-32 | tr a-f A-F)
	cat <<-EOF
	dn: uid=$1,ou=people,$B
	objectClass: account
	objectClass: posixAccount
	objectClass: sambaSamAccount
	uid: $1
	cn: $1
	uidNumber: $2
	gidNumber: 1000513
	homeDirectory: /share/homes/$1
	userPassword: $3
	sambaSID: $SID-$((2 * $2 + 1000))
	sambaAcctFlags: [U          ]
	sambaNTPassword: $nt
	sambaPwdLastSet: 1700000000

	EOF
}

# The profile of AppArmor holds for /usr/sbin/slapd, with the files of Ubuntu.
sudo apt-get install -qy --no-install-recommends slapd ldap-utils samba > /dev/null 2>&1
sudo systemctl stop slapd smbd nmbd 2> /dev/null || :
mkdir -p "$out/db"
cp /usr/sbin/slapd "$out/slapd"
schema=/usr/share/doc/samba/examples/LDAP/samba.schema
if [ -f $schema.gz ]; then
	gzip -dc $schema.gz > "$out/samba.schema"
elif [ -f $schema ]; then
	cp $schema "$out/samba.schema"
else
	curl -sfL -o "$out/samba.schema" \
	    https://raw.githubusercontent.com/samba-team/samba/samba-4.23.0/examples/LDAP/samba.schema
fi
PW=$(openssl rand -hex 9)
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=10.0.2.2 \
    -keyout "$out/key.pem" -out "$out/cert.pem" 2> /dev/null
cat > "$out/slapd.conf" <<EOF
include /etc/ldap/schema/core.schema
include /etc/ldap/schema/cosine.schema
include /etc/ldap/schema/inetorgperson.schema
include /etc/ldap/schema/nis.schema
include $out/samba.schema
modulepath /usr/lib/ldap
moduleload back_mdb
pidfile $out/pid
TLSCertificateFile $out/cert.pem
TLSCertificateKeyFile $out/key.pem
security simple_bind=128
database mdb
suffix "$B"
rootdn "cn=admin,$B"
rootpw $PW
directory $out/db
access to attrs=userPassword,sambaNTPassword by anonymous auth by * none
access to * by users read by * none
EOF
{
	printf 'dn: %s\nobjectClass: dcObject\nobjectClass: organization\no: q\ndc: q\n\n' "$B"
	unit people
	unit group
	printf 'dn: cn=ldapgrp,ou=group,%s\nobjectClass: posixGroup\n' "$B"
	printf 'cn: ldapgrp\ngidNumber: 1000513\nmemberUid: lu2\n'
} > "$out/first.ldif"
sudo "$out/slapd" -T add -f "$out/slapd.conf" -l "$out/first.ldif"
sudo "$out/slapd" -f "$out/slapd.conf" -h "ldap://127.0.0.1:389/ ldaps://127.0.0.1:636/"
trap 'sudo kill "$(sudo cat "$out/pid")"' EXIT

# AFP is off after the setup
echo '/sbin/setcfg Appletalk Enable TRUE; /etc/init.d/atalk.sh restart > /dev/null 2>&1' |
    guest 1200 || :
wait_for "AFP" afp_login "$user" "$password"
grep '^status' "$out/afp"
# the volumes can come later than the login
i=0
until grep -q 'came back: True' "$out/afp"; do
	i=$((i + 1))
	[ $i -lt 12 ] || {
		grep '^volumes' "$out/afp" || :
		tail -n 1 "$out/afp"
		guest 120 <<-'E' || :
		sed -n '/^\[Public\]/,$p' /etc/afp.conf | sed '1n;/^\[/,$d' |
		    head -n 20
		grep '^\[' /etc/afp.conf | head -n 20
		ls -ld /share/Public
		E
		fail "AFP does not give the data back"
	}
	sleep 10
	afp_login "$user" "$password" || :
done
echo "AFP: written and read"

# 1 is LDAPS.  slapd takes no password in the clear.
request ldapset -d domform=2 -d ldap_auth_type=1 -d ldap_server_type=2 \
    -d ldap_server_host=10.0.2.2 -d select_ldap_security=1 \
    --data-urlencode "ldap_base_dn=$B" \
    --data-urlencode "ldap_root_dn=cn=admin,$B" \
    --data-urlencode "ldap_password=$PW" \
    --data-urlencode "ldap_nss_base_password=ou=people,$B" \
    --data-urlencode "ldap_nss_base_group=ou=group,$B"
echo 'grep -q "^passwd:.*ldap" /etc/nsswitch.conf' | guest 300 || fail "it is not on"
SID=$(echo '/usr/local/samba/bin/net getlocalsid 2> /dev/null' | guest 600 |
    sed -n 's/.*: \(S-[0-9-]*\).*/\1/p')
[ -n "$SID" ] || fail "no SID"
{ person lu1 1000101 'p w%1'; person lu2 1000102 secret2; } |
    ldapadd -x -H ldaps://127.0.0.1:636 -D "cn=admin,$B" -w "$PW" > /dev/null

wait_for "lu1 is known" known lu1
known lu2 || fail "lu2 is not known"
! known nobodyx || fail "nobodyx is known"
echo 'id lu2 | grep -q "uid=1000102(lu2).*(ldapgrp)"' | guest 300 || fail "the ids of lu2"
echo "the users are known, and one that is not there is not"

wait_for "SMB takes lu1" smb_login lu1 'p w%1'
wait_for "AFP takes lu1" afp_login lu1 'p w%1'
all_take lu2 secret2
for bad in lu2:wrong lu2: nobodyx:secret2 "lu1:p w"; do
	! smb_login "${bad%%:*}" "${bad#*:}" || fail "SMB takes $bad"
	! afp_login "${bad%%:*}" "${bad#*:}" || fail "AFP takes $bad"
	[ -z "${ftp:-}" ] || ! ftp_login "${bad%%:*}" "${bad#*:}" ||
	    fail "FTP takes $bad"
done
# the refusals were not because the servers had gone
all_take lu2 secret2
echo "SMB, AFP${ftp:+ and FTP} take the right password; not a wrong one, an empty one or an unknown user"

request disableldap -d domform=0
! known lu1 || fail "lu1 is known without LDAP"
wait_for "SMB takes $user again" smb_login "$user" "$password"
echo "LDAP is off again"
