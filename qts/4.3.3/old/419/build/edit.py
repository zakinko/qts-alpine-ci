#!/usr/bin/python3 -I
"""edit.py tree
The changes to the scripts of QTS 4.3.3.2784 in the root of the flash.  Every
place must match as often as it is said here, so that a script of another
version stops the build instead of being changed half way.  What login.sh does
for OpenSSH 10 comes from old/x86/build/edit.py."""
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from scripts import change, ldap, nsswitch, smb

KEYS = r'''generte_ssh_key()
{
	# No key is shipped.  DSA is gone from OpenSSH 10.
	[ -d $SSHKEY_CONFIG_DIR ] || /bin/mkdir -p $SSHKEY_CONFIG_DIR
	/bin/rm -f ${SSHKEY_CONFIG_DIR}/ssh_host_dsa_key* /etc/ssh/ssh_host_dsa_key*
	for _type in rsa ed25519; do
		_key=${SSHKEY_CONFIG_DIR}/ssh_host_${_type}_key
		if [ ! -s $_key ] || [ ! -s $_key.pub ]; then
			/bin/rm -f $_key $_key.pub
			# 3072 bits would hold up the first boot for minutes
			_bits=; [ $_type != rsa ] || _bits="-b 2048"
			/usr/bin/ssh-keygen -q -t $_type $_bits -f $_key -N ""
		fi
		/bin/cp -a $_key $_key.pub /etc/ssh/
	done
	/bin/touch "/etc/config/ssh_key.fla"
	/bin/sync

@LINKS@}

listen_address()
{
	# the sshd of QNAP asked getbindaddr itself
	for _addr in `/sbin/getbindaddr SSH 2>/dev/null`; do
		echo -n "-o ListenAddress=$_addr "
	done
}

@CONF@	# lines that OpenSSH 10 does not know
	sed -i -e '/^[[:space:]]*Protocol[[:space:]]/d' -e '/^[[:space:]]*UsePrivilegeSeparation[[:space:]]/d' \
		-e '/^[[:space:]]*HostKey.*ssh_host_dsa_key/d' ${SSHD_CONF}
	/bin/grep -q '^[[:space:]]*HostKey.*ssh_host_ed25519_key' ${SSHD_CONF} || \
		sed -i '1i HostKey /etc/ssh/ssh_host_ed25519_key' ${SSHD_CONF}
'''

# The recycle bin of QTS was in its smbd.  vfs_recycle does it now, with our
# patch it reads "recycle bin" of each share.
RECYCLE = r'''		if [ `/sbin/getcfg "Network Recycle Bin" Enable -u -d FALSE` = TRUE ] &&
		   [ -f ${VFS_MODULE_PATH}/recycle.so ]; then
			vfs_module_list=${vfs_module_list}" recycle"
			/sbin/setcfg global "recycle:repository" "@Recycle" -f ${CONFIG}
			/sbin/setcfg global "recycle:keeptree" "yes" -f ${CONFIG}
			/sbin/setcfg global "recycle:versions" "yes" -f ${CONFIG}
			/sbin/setcfg global "recycle:directory_mode" "0777" -f ${CONFIG}
			# "tmp;temp" of QTS is "*.tmp *.temp" here
			exclude=""
			[ "x`/sbin/getcfg "Network Recycle Bin" "Exclude Extension Enable" -u -d FALSE`" != "xTRUE" ] ||
				exclude="`/sbin/getcfg "Network Recycle Bin" "Exclude Extension" -d "" | /bin/sed 's/[; ][; ]*/ /g; s/^ //; s/ $//; s/[^ ][^ ]*/*.&/g'`"
			/sbin/setcfg global "recycle:exclude" "$exclude" -f ${CONFIG}
		fi

'''


def keys(match):
    """KEYS, with the lines of QTS that make the links in /root/.ssh, and the
    beginning of the next function."""
    links = re.sub(r"^\t\t\t", "\t", match[1], flags=re.M)
    return KEYS.replace("@LINKS@", links).replace("@CONF@", match[2])


def main():
    init = os.path.join(sys.argv[1], "etc/init.d")
    change(os.path.join(init, "login.sh"), [
        (1, r"^generte_ssh_key\(\)\n\{.*?\n\t\tif \[ -d /etc/config/ssh \]; then\n"
         r"(.*?)\t\tfi\n.*?\n\}\n\n"
         r"(update_sshd_config\(\)\n\{\n    /sbin/mksshdconf\n)", keys),
        (1, r'"\$SSH -f \$\{SSHD_CONF\} -p \$SSH_PORT"',
         lambda m: '"$SSH -f ${SSHD_CONF} -p $SSH_PORT `listen_address`"'),
    ])
    # update_img.sh holds these three back while it writes the flash, through
    # links in /root to busybox.  Let them go to the wrappers.  /sbin/busybox,
    # where it points them afterwards, has never been in this image.
    change(os.path.join(init, "update_img.sh"), [
        (3, r"/bin/ln -sf /s?bin/busybox /root/(reboot|poweroff|halt)$",
         r"/bin/ln -sf /alp/bin/\1 /root/\1"),
        (3, r"/bin/ln -sf /sbin/busybox /sbin/(reboot|poweroff|halt)$",
         r"/bin/ln -sf /alp/bin/\1 /sbin/\1"),
    ])
    # The versions are compared as text, where 4.23 comes before 4.4.  A 9 in
    # front of a minor version of two digits puts it after.  qnap_macea keeps
    # what Macs store in a format of QNAP and is not in our Samba.
    change(os.path.join(init, "samba4.sh"), [
        (2, r"^\tsamba_version=`\$\{smbd_bin\} -V`$",
         lambda m: r"""	samba_version=`${smbd_bin} -V | /bin/sed 's/ 4\.\([0-9][0-9]\)/ 4.9\1/'`"""),
        (1, r"^\t\t\t\[ -f \$\{VFS_MODULE_PATH\}/qnap_macea\.so \] &&\n", ""),
        (1, r"catia fruit qnap_macea streams_depot", "catia fruit streams_depot"),
        (1, r'^\t\tif \[ "x\$\{ads_support\}" == "xYES" \]; then\n',
         lambda m: RECYCLE + m.group(0)),
    ])
    # every NAS had the same key, see files/own_cert.sh of old/x86
    for name in "stunnel.sh", "ftp.sh", "ldap_server.sh":
        change(os.path.join(init, name), [
            (1, r"^prepare_cert_key\(\)\n\{\n",
             lambda m: m.group(0) + "\t/etc/init.d/own_cert.sh\n")])
    # afpd has no option for the pid file any more, and only condrestart
    # looked at that file
    change(os.path.join(init, "atalk.sh"), [
        (1, r'afpd -F /etc/afp\.conf -p /var/afpd3\.pid"',
         'afpd -F /etc/afp.conf"'),
        (1, r"\[ -f /var/afpd3\.pid \] &&", "/bin/pidof afpd >/dev/null &&"),
    ])
    nsswitch(init)
    ldap(init)
    smb(os.path.join(init, "samba4.sh"))
    # rpc.nfsd has no NFS 2 to switch off any more, and stops at the option.
    change(os.path.join(init, "nfs"), [(1, r'"-N 3 -N 2"', '"-N 3"')])
    # libtrash is a library of glibc; mod_qts of our proftpd does the same.
    change(os.path.join(init, "ftp.sh"), [
        (1, r"LD_PRELOAD=/usr/local/lib/libtrash\.so ", "")])
    # The link would go into /etc/avahi if mDNSResponderPosix has made it.
    change(os.path.join(init, "installtgz.sh"), [
        (1, r"^\t\t(?=/bin/ln -sf \$\{MNT_POINT\}/opt/avahi0630/etc/avahi "
         r"/etc/avahi$)", "\t\t/bin/rm -rf /etc/avahi\n\t\t"),
    ])


main()
