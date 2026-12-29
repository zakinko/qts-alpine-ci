#!/bin/sh
# own_cert.sh: a certificate of this machine alone, as the default one of QTS.
# The one that QNAP ships has its private key in every firmware, so anyone can stand in for the NAS.
# An imported certificate is left alone.
PATH=/bin:/sbin:/usr/bin:/usr/sbin
own=/etc/config/own_cert
conf=/etc/config/stunnel
def=/etc/default_config/stunnel
shipped=616952655	# cksum of backup.cert in 4.2.6
umask 077

[ -x /usr/bin/openssl ] || exit 1
lock=/tmp/own_cert.lock
i=0
until /bin/mkdir $lock 2>/dev/null; do
	i=$((i + 1)); [ $i -le 60 ] || exit 1
	/bin/sleep 1
done
trap '/bin/rmdir $lock' EXIT

if [ ! -s $own/cert ] || [ ! -s $own/key ]; then
	/bin/mkdir -p $own || exit 1
	name=`/bin/hostname | /bin/tr -cd 'A-Za-z0-9.-' | /bin/cut -c1-64`
	/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 -subj "/CN=${name:-NAS}" \
		-keyout $own/key.new -out $own/cert.new 2>/dev/null || exit 1
	/bin/mv $own/key.new $own/key && /bin/mv $own/cert.new $own/cert || exit 1
fi

/bin/mkdir -p $def
/bin/cp $own/key $def/backup.key
/bin/cp $own/cert $def/backup.cert
/bin/cat $own/key $own/cert > $def/stunnel.pem

# an update from the official firmware leaves the shipped one in the configuration
if [ -f $conf/backup.cert ] && [ "`/sbin/cksum < $conf/backup.cert | /bin/cut -d ' ' -f 1`" = $shipped ]; then
	/bin/cp $def/backup.key $def/backup.cert $def/stunnel.pem $conf/
fi
exit 0
