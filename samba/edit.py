#!/usr/bin/env python3
#
# edit.py FILE...: change the scripts of QTS for the Samba of Alpine
#
# FILE is samba4.sh, or hostname.sh, network.sh or nsswitch.sh of etc/init.d.
# Each place is looked up by a name or a setting in it and has to be there as
# often as it says here, so a script that QNAP has changed is refused.  New
# functions are in add/.  A file that has them already stays as it is, unless
# they are other ones: then start from the script of QNAP.

import os
import re
import sys

ADD = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'add')

TM = r'^(\t+)\S+ (-e )?\$tm_display_name "vol size limit"'


def added(name):
    with open(os.path.join(ADD, name)) as f:
        return f.read()


def mac_size(match):
    """What smbd of Alpine reads next to what the one of QNAP does."""
    tabs, off = match.group(1), match.group(2)
    names = ('fruit:time machine', 'fruit:time machine max size')
    if off:
        lines = ['/sbin/setcfg -e $tm_display_name "%s" -f ${CONFIG}' % n
                 for n in names]
    else:
        lines = ['# only QNAP\'s smbd reads "vol size limit", in MB; '
                 'Capacity is in GB',
                 '/sbin/setcfg $tm_display_name "%s" yes -f ${CONFIG}' % names[0],
                 '/sbin/setcfg $tm_display_name "%s" "${quota}G" -f ${CONFIG}'
                 % names[1]]
    return match.group(0) + ''.join('\n' + tabs + line for line in lines)


def rebind(match):
    """hostname.sh: a restart of nmbd when QTS is up, else only rebind."""
    test, command = match.groups()
    return ('if ' + test + '; then\n\t' + command + '\nelse\n'
            '\t# an address that comes while the system boots\n'
            '\t/etc/init.d/smb.sh rebind 1>/dev/null 2>&1 &\nfi')


def after(text):
    return lambda match: match.group(0) + '\n' + text.rstrip('\n')


def before(text):
    return lambda match: text.rstrip('\n') + '\n' + match.group(0)


def to(text):
    return lambda match: text.rstrip('\n')


# file: (places, pattern, what goes there)
EDITS = {
    'samba4.sh': [
        (1, r'^SERVICE_BINDING_CONF=.*$',
         after('SMB_BIND_ADDRS="/var/run/smb_bind.addrs"')),
        (1, r'^_init_printer\(\)\n(?:.*\n)*?\}$',
         lambda m: m.group(0) + '\n\n' + added('idmap.sh').rstrip('\n')),
        (1, r"^\t\S+ -e global 'obey pam restrictions'.*$", to('''\
	# /etc/pam.d/samba asks appriv and user_expiry, QNAP's smbd did it itself
	/sbin/setcfg global 'obey pam restrictions' yes -f ${CONFIG}
	# defaults of the samba of Alpine that differ from the ones of QNAP;
	# a value somebody has set stays
	_set_if_unset "strict sync" no
	_set_if_unset "server multi channel support" no
	_set_if_unset "ea support" no
	_set_if_unset "smb3 unix extensions" no
	_init_idmap''')),
        (3, TM + '.*$', mac_size),
        (1, r'^\t\S+ home "root preexec".*$', to('''\
	# %q, the uid, is only in the samba of QNAP.  smb_account_check makes the
	# folder at the login.
	/sbin/setcfg home "root preexec" "" -f ${CONFIG}''')),
        (1, r'^_install_utility_and_script\(\)$',
         lambda m: added('binding.sh') + '\n' + m.group(0)),
        (1, r'^\t_migrate_service_binding_interfaces$', lambda m:
         '\t_drop_applied_binding\n' + m.group(0) +
         '\n\t_apply_service_binding\n\t_add_own_name_to_hosts'),
        (1, r'^  nmbdrestart\)$', after('\t_add_own_name_to_hosts')),
        (1, r'^ *echo -n "Restarting nmbd.*$', before('\t_rebind_smbd')),
        (1, r'^  restart\)$', before('  rebind)\n\t_rebind_smbd\n\t;;')),
    ],
    'hostname.sh': [
        (1, r'^\S*echo \$name > /etc/hostname$', after('''\
# resolvable without DNS also as long as no interface has an address
[ -z "$name" ] || echo "127.0.1.1 $name" >> /etc/hosts''')),
        (1, r'^(\[ "x\$SYS_STARTED.*?\]) && (.*nmbdrestart.*)$', rebind),
    ],
    'network.sh': [
        (1, r'^( *)\S+ \$\{HOSTS_TMP\} \$\{HOSTS\}$', before('''\
    # resolvable without DNS also as long as no interface has an address
    [ -z "${host_name}" ] || /bin/echo "127.0.1.1  ${host_name}" >> ${HOSTS_TMP}''')),
    ],
    'nsswitch.sh': [
        (1, r'^# \$1: keyword\..*\nappend_', lambda m:
         added('nscd.sh') + '\n' + m.group(0)),
        (2, r'^\t\S+ -f \$\{NSS_CONFIG\}\.tmp$', after('\trestart_nscd')),
    ],
}
FUNCTIONS = {'samba4.sh': ['idmap.sh', 'binding.sh'], 'nsswitch.sh': ['nscd.sh']}
DONE = {'samba4.sh': 'SMB_BIND_ADDRS=', 'nsswitch.sh': 'restart_nscd',
        'hostname.sh': 'smb.sh rebind', 'network.sh': '|| /bin/echo "127.0.1.1'}


def edit(path):
    name = os.path.basename(path)
    if name not in EDITS:
        sys.exit('edit.py: nothing to do for ' + name)
    with open(path, encoding='utf-8', errors='surrogateescape', newline='') as f:
        text = f.read()
    if DONE[name] in text:
        if all(added(n) in text for n in FUNCTIONS.get(name, [])):
            return
        sys.exit('edit.py: %s has other changes, start from the one of QNAP' % path)
    for places, pattern, new in EDITS[name]:
        text, n = re.subn(pattern, new, text, flags=re.M)
        if n != places:
            sys.exit('edit.py: %s has changed, %d of %d: %s'
                     % (path, n, places, pattern))
    with open(path, 'w', encoding='utf-8', errors='surrogateescape', newline='') as f:
        f.write(text)


if len(sys.argv) < 2:
    sys.exit('usage: edit.py FILE...')
for file in sys.argv[1:]:
    edit(file)
