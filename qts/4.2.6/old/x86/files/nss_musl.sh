#!/bin/sh
# nss_musl.sh: give the programs of musl the users of the domain and of the LDAP server
# musl has no modules for users. It asks an nscd of its own, which runs only while one of the two is
# in use. The programs of glibc do not ask that one: they load the modules themselves.
NSCD=/alp/usr/sbin/nscd
NSLCD=/alp/usr/sbin/nslcd-qts
CONF=/etc/nscd-musl.conf

# stop NAME PROGRAM: and wait until it is gone, because nscd removes its socket at the end
stop()
{
	/sbin/daemon_mgr $1 stop $2 >/dev/null 2>&1
	/bin/kill `/bin/pidof $1` >/dev/null 2>&1
	for i in 1 2 3 4 5 6 7 8 9 10; do
		/bin/pidof $1 >/dev/null || break
		/bin/usleep 200000
	done
}

[ -x $NSCD ] || exit 0
# daemon_mgr takes long even for what does not run, and SMB waits for this
if [ -f $CONF ]; then
	stop nscd $NSCD
	stop nslcd $NSLCD
	/bin/rm -f $CONF
fi

modules=""
[ -f /var/lock/subsys/winbind ] && modules="winbind"
/bin/grep "^passwd:.*ldap" /etc/nsswitch.conf >/dev/null 2>&1 && modules="$modules ldap"
[ -n "$modules" ] || exit 0

/bin/mkdir -p /var/run/nscd
echo "passwd: $modules" > $CONF
echo "group: $modules" >> $CONF
# What a module asks must not come back to it: nslcd, and the programs of Samba that winbindd waits for
rules=""
case $modules in *ldap*)
	rules=" -x nslcd:ldap"
	/sbin/daemon_mgr nslcd start "$NSLCD -n &" >/dev/null 2>&1;;
esac
for name in samba-dcerpcd rpcd_classic rpcd_epmapper rpcd_fsrvp rpcd_lsad rpcd_mdssvc rpcd_spoolss rpcd_winreg; do
	rules="$rules -x $name:winbind"
done
/sbin/daemon_mgr nscd start "$NSCD -c $CONF -s /var/run/nscd/musl -j 256$rules &" >/dev/null 2>&1
exit 0
