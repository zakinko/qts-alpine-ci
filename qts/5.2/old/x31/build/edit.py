#!/usr/bin/python3 -I
"""edit.py tree
The changes to the scripts of QTS 5.2 in its initramfs.  Every place must match
as often as it is said here, so that a script of another version stops the
build instead of being changed half way."""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "../../419/build"))
from scripts import change, ldap, nsswitch


def main():
    init = os.path.join(sys.argv[1], "etc/init.d")
    # rpc.nfsd has no NFS 2 to switch any more, and stops at the option.
    change(os.path.join(init, "nfs"), [
        (1, r'"-V 3 -V 2"', '"-V 3"'),
        (1, r'"-N 3 -N 2"', '"-N 3"'),
    ])
    # afpd has no option for the pid file any more, and only condrestart
    # looked at that file
    change(os.path.join(init, "atalk.sh"), [
        (1, r'afpd -F /etc/afp\.conf -p /var/afpd3\.pid"',
         'afpd -F /etc/afp.conf"'),
        (1, r"\[ -f /var/afpd3\.pid \] &&", "/bin/pidof afpd >/dev/null &&"),
    ])
    nsswitch(init)
    ldap(init)


main()
