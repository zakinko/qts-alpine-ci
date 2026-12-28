# musl does not read nsswitch.conf and has no modules, it asks nscd for the
# users /etc/passwd does not have.  nscd reads nsswitch.conf only when it is
# started.  Without winbind and ldap there is nothing to ask it for.
#
# The old one has to be gone before the new one starts: it removes the socket
# when it exits, and that would be the socket of the new one.
restart_nscd()
{
	[ -x /usr/sbin/nscd ] || return 0

	/sbin/daemon_mgr nscd stop /usr/sbin/nscd >/dev/null 2>&1
	for pid in `/bin/pidof nscd`; do
		/bin/kill -TERM $pid 2>/dev/null
	done
	for i in {1..20}; do
		/bin/pidof nscd >/dev/null || break
		/bin/usleep 100000
	done
	for pid in `/bin/pidof nscd`; do
		/bin/kill -KILL $pid 2>/dev/null
	done
	/bin/grep -E "^passwd:.*(winbind|ldap)" ${NSS_CONFIG} >/dev/null 2>&1 || return 0
	/bin/mkdir -p /var/run/nscd

	# winbindd asks samba-dcerpcd and the rpcd_* it starts.  If their own
	# lookups came back to winbindd both would wait for ever.  samba stops
	# that with a variable in the process, which nscd can not see.
	# They also have to find a free thread when lookups wait for winbindd in
	# the others, by default there is only one.
	rules=""
	for name in samba-dcerpcd rpcd_classic rpcd_epmapper rpcd_fsrvp \
	    rpcd_lsad rpcd_mdssvc rpcd_spoolss rpcd_winreg; do
		rules="$rules -x $name:winbind"
	done
	/sbin/daemon_mgr nscd start "/usr/sbin/nscd -j 256$rules &" >/dev/null 2>&1
}
