#!/usr/bin/python3 -I
# smbedit.py INITRD_TREE: samba4.sh of QTS 4.2.6 for the Samba of Alpine. The recycle bin was in the
# smbd of QNAP; vfs_recycle does it now, and with our patch it reads "recycle bin" of each share.
import os, sys

sys.dont_write_bytecode = True
h = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(h, '../../419/build'))
from scripts import RPCD, change

RECYCLE = r'''	if [ "x`/sbin/getcfg "Network Recycle Bin" Enable -u -d FALSE`" = "xTRUE" ]; then
		vfs_objects="`/sbin/getcfg global "vfs objects" -d "" -f ${CONFIG}`"
		/sbin/setcfg global "vfs objects" "${vfs_objects:+$vfs_objects }recycle" -f ${CONFIG}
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
PLACE = '	_init_aio\n	_fix_141301\n'


def main():
    path = os.path.join(sys.argv[1], 'etc/init.d/samba4.sh')
    raw = open(path, encoding='latin-1', newline='').read()
    if raw.count(PLACE) != 1:
        sys.exit(f'{path}: not the script of 4.2.6')
    with open(path, 'w', encoding='latin-1', newline='') as f:
        f.write(raw.replace(PLACE, PLACE.replace('\t_fix', RECYCLE + '\t_fix')))
    # samba-dcerpcd of Samba 4.16 and later is no child of smbd: see RPCD
    change(path, [
        (1, r'^_disable_GPO\(\)', lambda m: RPCD + m.group(0)),
        (1, r'^\t\techo " nmbd\."\n', lambda m: m.group(0) + '\t\t_stop_rpcd\n'),
        (1, r'^\t/bin/rm /usr/local/samba/var/run/\* -rf > /dev/null 2>&1\n', lambda m: '\t_stop_rpcd\n' + m.group(0))])
    # the libraries that samba.sh puts in the package
    with open(os.path.join(sys.argv[1], 'etc/ld-musl-i386.path'), 'a', encoding='ascii') as f:
        f.write('/usr/local/samba/alp/lib:/usr/local/samba/alp/usr/lib\n')


main()
