#!/usr/bin/python3 -I
# edit.py INITRD_TREE: the changes to the scripts of QTS 4.2.6. Every place must match once,
# so a script of another version stops the build instead of being changed half way.
import os, re, sys

KEYS = r'''generte_ssh_key()
{
	# No key is shipped. The ones that every machine had in common are made anew.
	[ -d $SSHKEY_CONFIG_DIR ] || /bin/mkdir -p $SSHKEY_CONFIG_DIR
	[ -f /etc/config/ssh_key.fla ] || /bin/rm -f ${SSHKEY_CONFIG_DIR}/ssh_host_*_key*
	/bin/rm -f ${SSHKEY_CONFIG_DIR}/ssh_host_dsa_key* /etc/ssh/ssh_host_dsa_key*
	for _type in ed25519 rsa; do
		_key=${SSHKEY_CONFIG_DIR}/ssh_host_${_type}_key
		if [ ! -s $_key ] || [ ! -s $_key.pub ]; then
			/bin/rm -f $_key $_key.pub
			# 3072 bits would hold up the first boot for a minute or more on an Atom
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

set_option()'''

CONF = r'''update_sshd_config()
{
	# lines that OpenSSH 10 does not know
	sed -i -e '/^[[:space:]]*Protocol[[:space:]]/d' -e '/^[[:space:]]*UsePrivilegeSeparation[[:space:]]/d' \
		-e '/^[[:space:]]*HostKey.*ssh_host_dsa_key/d' ${SSHD_CONF}
	/bin/grep -q '^[[:space:]]*HostKey.*ssh_host_ed25519_key' ${SSHD_CONF} || \
		sed -i '1i HostKey /etc/ssh/ssh_host_ed25519_key' ${SSHD_CONF}
'''


ALP = r'''alp_on_tmpfs()
{
	# What rootfs2 has in /alp does not fit on the ramdisk with the rest. The /alp of the
	# ramdisk stays below, so the shell is there with and without this mount.
	/bin/grep -q ' /alp tmpfs ' /proc/mounts && return 0
	/bin/mkdir -p /alp.new
	/bin/mount -t tmpfs -o size=64M,mode=755 tmpfs /alp.new || return 1
	/bin/cp -a /alp/. /alp.new/ && /bin/mount --bind /alp.new /alp
	_ret=$?
	/bin/umount /alp.new
	/bin/rmdir /alp.new
	return $_ret
}

extract_rootfs2()
{
'''


def change(path, pairs):
    raw = open(path, encoding='latin-1', newline='').read()
    for old, new in pairs:
        n = len(re.findall(old, raw, re.S)) if isinstance(old, str) else 0
        if n != 1:
            sys.exit(f'{path}: {n} matches for {old[:60]!r}')
        raw = re.sub(old, new if callable(new) else lambda m: new, raw, count=1, flags=re.S)
    with open(path, 'w', encoding='latin-1', newline='') as f:
        f.write(raw)


def keys(match):
    """KEYS, with the lines of QTS that make the links in /root/.ssh."""
    return KEYS.replace('@LINKS@', re.sub(r'^\t\t\t', '\t', match[1], flags=re.M))


def main():
    init = os.path.join(sys.argv[1], 'etc/init.d')
    change(os.path.join(init, 'login.sh'), [
        (r'generte_ssh_key\(\)\n\{.*?\n\t\tif \[ -d /etc/config/ssh \]; then\n(.*?)\t\tfi\n.*?\n\}\n\nset_option\(\)', keys),
        (r'update_sshd_config\(\)\n\{\n', CONF),
        (r'"\$SSH -f \$\{SSHD_CONF\} -p \$SSH_PORT"', '"$SSH -f ${SSHD_CONF} -p $SSH_PORT `listen_address`"'),
    ])
    # rootfs2.bz keeps its name, which the updater knows, and is xz inside
    change(os.path.join(init, 'mountall'), [
        (r'extract_rootfs2\(\)\n\{\n', ALP),
        (r'/bin/tar xjf \$\{ROOTFS2\} -C / 2>/dev/null',
         'alp_on_tmpfs || /bin/echo "mountall: /alp stays on the ramdisk."\n'
         '\t\t\t( set -o pipefail; /alp/bin/busybox unxz -c ${ROOTFS2} | /bin/tar xf - -C / 2>/dev/null )\n'
         '\t\t\tif [ $? != 0 ]; then\n'
         '\t\t\t\t/bin/echo "mountall: ${ROOTFS2} of $1 did not unpack."\n'
         '\t\t\t\t/bin/umount $1 1>/dev/null 2>&1\n'
         '\t\t\t\treturn 1\n'
         '\t\t\tfi')])

    # The shipped certificate is out of the tree, and this makes one before it is asked for
    for name in 'stunnel.sh', 'ftp.sh', 'ldap_server.sh':
        change(os.path.join(init, name), [
            (r'prepare_cert_key\(\)\n\{\n', 'prepare_cert_key()\n{\n\t/etc/init.d/own_cert.sh\n')])
    # The pid file of the new radvd is in a directory that does not exist here
    change(os.path.join(init, 'radvd.sh'), [
        (r'/usr/sbin/radvd -d 1 -C', '/usr/sbin/radvd -p /var/run/radvd.pid -d 1 -C')])
    # The nscd that the programs of musl ask follows winbindd and the LDAP client
    change(os.path.join(init, 'winbind'), [
        (r'\tidmap_rid=`/sbin/getcfg Samba "idmap_rid" -d "FALSE"`\n',
         '\t/etc/init.d/nss_musl.sh\n\tidmap_rid=`/sbin/getcfg Samba "idmap_rid" -d "FALSE"`\n'),
        (r'\t\[ ! -f /var/lock/subsys/winbind \] \|\| rm -f /var/lock/subsys/winbind\n',
         '\t[ ! -f /var/lock/subsys/winbind ] || rm -f /var/lock/subsys/winbind\n\t/etc/init.d/nss_musl.sh\n')])
    change(os.path.join(init, 'ldap.sh'), [
        (r'\t\t\t/bin/rm -f \$\{NSS_CONFIG\}\.tmp \$\{NSS_CONFIG\}\.tmp1\n',
         '\t\t\t/bin/rm -f ${NSS_CONFIG}.tmp ${NSS_CONFIG}.tmp1\n\t\t\t/etc/init.d/nss_musl.sh\n'),
        (r'\n\t/bin/rm -f \$\{NSS_CONFIG\}\.tmp \$\{NSS_CONFIG\}\.tmp1\n',
         '\n\t/bin/rm -f ${NSS_CONFIG}.tmp ${NSS_CONFIG}.tmp1\n\t/etc/init.d/nss_musl.sh\n')])
    # rpc.nfsd has no NFS 2 to switch off any more, and stops at the option
    change(os.path.join(init, 'nfs'), [(r'"-N 3 -N 2"', '"-N 3"')])
    # /etc/avahi is a directory if mDNSResponderPosix ran before the package came, and the link would go into it
    change(os.path.join(init, 'installtgz.sh'), [
        (r'\t\t/bin/ln -sf \$\{MNT_POINT\}/opt/avahi0630/etc/avahi /etc/avahi\n',
         '\t\t/bin/rm -rf /etc/avahi\n\t\t/bin/ln -sf ${MNT_POINT}/opt/avahi0630/etc/avahi /etc/avahi\n')])
    # afpd has no option for the pid file any more, and only condrestart looked at it
    change(os.path.join(init, 'atalk.sh'), [
        (r'afpd -F /etc/afp\.conf -p /var/afpd3\.pid"', 'afpd -F /etc/afp.conf"'),
        (r'\[ -f /var/afpd3\.pid \] &&', '/bin/pidof afpd >/dev/null &&')])


main()
