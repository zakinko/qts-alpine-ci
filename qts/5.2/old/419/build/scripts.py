"""What edit.py of old/419 and of old/x31 both do to the scripts of QTS."""
import os
import re
import sys

# musl has no modules for users.  It asks an nscd of its own, which runs only
# while winbind is in nsswitch.conf.  The programs of glibc do not ask that one.
# The old nscd must be gone first, because it removes the socket at its end.
# The rpcd_* of Samba, which winbindd waits for, must not come back to winbindd.
NSCD = r'''restart_nscd()
{
	NSCD=/alp/usr/sbin/nscd
	[ -x $NSCD ] || return 0

	/sbin/daemon_mgr nscd stop $NSCD >/dev/null 2>&1
	/bin/kill `/bin/pidof nscd` >/dev/null 2>&1
	for i in 1 2 3 4 5 6 7 8 9 10; do
		/bin/pidof nscd >/dev/null || break
		/bin/usleep 200000
	done
	/bin/grep "^passwd:.*winbind" ${NSS_CONFIG} >/dev/null 2>&1 || return 0

	/bin/mkdir -p /var/run/nscd
	echo "passwd: winbind" > /etc/nscd-musl.conf
	echo "group: winbind" >> /etc/nscd-musl.conf
	rules=""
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
