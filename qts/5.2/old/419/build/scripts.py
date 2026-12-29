"""What edit.py of old/419 and of old/x31 both do to the scripts of QTS."""
import os
import re
import sys

# musl has no modules for users.  It asks an nscd of its own, which runs only
# while winbind or ldap is in nsswitch.conf.  The programs of glibc do not ask
# that one.  For ldap it asks nslcd, which must not come back to it either.
# The old nscd must be gone first, because it removes the socket at its end.
# The rpcd_* of Samba, which winbindd waits for, must not come back to winbindd.
NSCD = r'''restart_nscd()
{
	NSCD=/alp/usr/sbin/nscd
	NSLCD=/alp/usr/sbin/nslcd-qts
	[ -x $NSCD ] || return 0

	/sbin/daemon_mgr nscd stop $NSCD >/dev/null 2>&1
	/bin/kill `/bin/pidof nscd` >/dev/null 2>&1
	for i in 1 2 3 4 5 6 7 8 9 10; do
		/bin/pidof nscd >/dev/null || break
		/bin/usleep 200000
	done
	/sbin/daemon_mgr nslcd stop $NSLCD >/dev/null 2>&1
	/bin/kill `/bin/pidof nslcd` >/dev/null 2>&1
	module=""
	[ -x $NSLCD ] && /bin/grep "^passwd:.*ldap" ${NSS_CONFIG} >/dev/null 2>&1 && module=ldap
	/bin/grep "^passwd:.*winbind" ${NSS_CONFIG} >/dev/null 2>&1 && module=winbind
	[ -n "$module" ] || return 0

	/bin/mkdir -p /var/run/nscd
	echo "passwd: $module" > /etc/nscd-musl.conf
	echo "group: $module" >> /etc/nscd-musl.conf
	rules=""
	if [ $module = ldap ]; then
		for i in 1 2 3 4 5 6 7 8 9 10; do
			/bin/pidof nslcd >/dev/null || break
			/bin/usleep 200000
		done
		rules=" -x nslcd:ldap"
		/sbin/daemon_mgr nslcd start "$NSLCD -n &" >/dev/null 2>&1
	fi
	for name in samba-dcerpcd rpcd_classic rpcd_epmapper rpcd_fsrvp \
	    rpcd_lsad rpcd_mdssvc rpcd_spoolss rpcd_winreg; do
		rules="$rules -x $name:winbind"
	done
	/sbin/daemon_mgr nscd start "$NSCD -c /etc/nscd-musl.conf -s /var/run/nscd/musl -j 256$rules &" >/dev/null 2>&1
}

'''


def change(path, pairs):
    with open(path, encoding="latin-1", newline="") as f:
        text = f.read()
    for count, old, new in pairs:
        n = len(re.findall(old, text, re.S | re.M))
        if n != count:
            sys.exit("%s: %d matches for %.60r" % (path, n, old))
        text = re.sub(old, new, text, flags=re.S | re.M)
    with open(path, "w", encoding="latin-1", newline="") as f:
        f.write(text)


def nsswitch(init):
    """The nscd of musl follows /etc/nsswitch.conf.  The function goes in front
    of the first one of the script, with the comment above that."""
    change(os.path.join(init, "nsswitch.sh"), [
        (1, r"^#[^\n]*\nappend_keyword_into_nsswitch\(\)\n",
         lambda m: NSCD + m.group(0)),
        (2, r'^\t\[ "x\$\?" != "x0" \] && /bin/cp \$\{NSS_CONFIG\}\.tmp '
         r"\$\{NSS_CONFIG\}\n", lambda m: m.group(0) + "\trestart_nscd\n"),
    ])


def ldap(init):
    """The settings can change while ldap stays in nsswitch.conf."""
    change(os.path.join(init, "nsswitch.sh"), [
        (1, r"^  append_winbind\)$", "  restart_nscd)\n\trestart_nscd\n\t;;\n"
         "  append_winbind)"),
    ])
    change(os.path.join(init, "ldap.sh"), [
        (1, r"^\t\t\t_nsswitch_sh append_ldap\n",
         lambda m: m.group(0) + "\t\t\t_nsswitch_sh restart_nscd\n")])


# samba-dcerpcd of Samba 4.16 and later is no child of smbd, and stays after
# "smb.sh stop".  smb.sh removes all sockets of msg.sock: a samba-dcerpcd that
# lives on hands its clients to its workers through a socket that is gone, and
# the list of the shares hangs until the client gives up.
RPCD = r"""# Whoever removes the sockets of msg.sock must stop those who listen there.
_stop_rpcd()
{
	RPCD_PIDS="`/bin/pidof samba-dcerpcd rpcd_classic rpcd_epmapper rpcd_fsrvp rpcd_lsad rpcd_mdssvc rpcd_spoolss rpcd_winreg`"
	[ "x${RPCD_PIDS}" != "x" ] || return 0
	/bin/kill -TERM ${RPCD_PIDS} >/dev/null 2>&1
	for i in 1 2 3 4 5 6 7 8 9 10; do
		/bin/pidof samba-dcerpcd >/dev/null || return 0
		/bin/usleep 200000
	done
	/bin/kill -KILL ${RPCD_PIDS} >/dev/null 2>&1
}

"""


def smb(script):
    """samba4.sh, which takes the place of smb.sh when Samba is unpacked."""
    change(script, [
        (1, r"^# Init messaging msg\.lock[^\n]*\n_init_messaging_tmpfs\(\)\n\{\n",
         lambda m: RPCD + m.group(0) + "\t_stop_rpcd\n"),
        (1, r"^_umount_messaging_tmpfs\(\)\n\{\n",
         lambda m: m.group(0) + "\t_stop_rpcd\n"),
    ])
