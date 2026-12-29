#!/usr/bin/env python3
"""smbedit.py FILE: samba4.sh of QTS 5.2 for the Samba of Alpine

The smbd of QNAP has things that ours does with a module or by another name.
Each place has to be there as often as it says here, so a script that QNAP has
changed is refused.
"""
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "../../419/build"))
from scripts import smb

# qnap_macea.so is of QNAP; fruit and streams_depot are enough for the streams.
STREAMS = '''		[ -f ${VFS_MODULE_PATH}/qnap_macea.so ] &&
'''

# The recycle bin was in smbd.  vfs_recycle with our patch reads "recycle bin"
# of each share.  "tmp;temp" of QTS is "*.tmp *.temp" here.
RECYCLE = '''	# Network Recycle Bin
	/sbin/setcfg -e global "recycle:exclude" -f ${CONFIG}
	if [ "x`/sbin/getcfg "Network Recycle Bin" Enable -u -d FALSE`" = "xTRUE" ]; then
		vfs_module_list=${vfs_module_list}" recycle"
		/sbin/setcfg global "recycle:repository" "@Recycle" -f ${CONFIG}
		/sbin/setcfg global "recycle:keeptree" "yes" -f ${CONFIG}
		/sbin/setcfg global "recycle:versions" "yes" -f ${CONFIG}
		/sbin/setcfg global "recycle:directory_mode" "0777" -f ${CONFIG}
		if [ "x`/sbin/getcfg "Network Recycle Bin" "Exclude Extension Enable" -u -d FALSE`" = "xTRUE" ]; then
			/sbin/setcfg global "recycle:exclude" "`/sbin/getcfg "Network Recycle Bin" "Exclude Extension" -d "" | /bin/sed 's/[; ][; ]*/ /g; s/^ //; s/ $//; s/[^ ][^ ]*/*.&/g'`" -f ${CONFIG}
		fi
	fi

'''
# where samba4.sh writes the list of the modules
MODULES = re.compile(r'^\t/sbin/setcfg -e global "vfs objects" .*\n(?=\tif )', re.M)

# only the smbd of QNAP reads "vol size limit", in MB; Capacity is in GB
SIZE = re.compile(r'^(\t+)/sbin/setcfg (-e )?\$tm_display_name "vol size limit".*\n', re.M)


def size(match):
    tabs, off = match.group(1), match.group(2)
    names = 'fruit:time machine', 'fruit:time machine max size'
    if off:
        lines = ['/sbin/setcfg -e $tm_display_name "%s" -f ${CONFIG}' % n for n in names]
    else:
        lines = ['/sbin/setcfg $tm_display_name "%s" yes -f ${CONFIG}' % names[0],
                 '/sbin/setcfg $tm_display_name "%s" "${quota}G" -f ${CONFIG}' % names[1]]
    return match.group(0) + ''.join(tabs + line + '\n' for line in lines)


def replace(text, old, new):
    if text.count(old) != 1:
        sys.exit("smbedit.py: not once: " + old.strip().splitlines()[0])
    return text.replace(old, new)


def main():
    path = sys.argv[1]
    with open(path, encoding='latin-1', newline='') as f:
        text = f.read()
    text = replace(text, STREAMS, '')
    text = replace(text, '" fruit qnap_macea streams_depot"', '" fruit streams_depot"')
    text, n = MODULES.subn(lambda m: RECYCLE + m.group(0), text)
    if n != 1:
        sys.exit('smbedit.py: "vfs objects" is there %d times' % n)
    text, n = SIZE.subn(size, text)
    if n != 3:
        sys.exit('smbedit.py: "vol size limit" is there %d times' % n)
    with open(path, 'w', encoding='latin-1', newline='') as f:
        f.write(text)
    smb(path)


main()
