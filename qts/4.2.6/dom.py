#!/usr/bin/python3 -I
"""dom.py OUT MB SECTORS BOOTDIR: the boot disk of a NAS with QTS 4.2.6

It has MB megabytes, and SECTORS in each of the two copies of the system.  The
partitions are where QTS looks for them: 1 for the boot loader, which is not
needed here and stays empty, 2 and 3 for the copies, 5 is spare, and 6 has the
settings.  Both copies get the files of BOOTDIR in boot/, as an update leaves
them.  Needs mke2fs, and root for the owners of the files.
"""
import os
import shutil
import struct
import subprocess
import sys
import tempfile

SECTOR = 512
MB = 1024 * 1024 // SECTOR
GAP = 63                        # before a file system in a track of its own


def entry(kind, start, count, active=0):
    # the old address of cylinder, head and sector is at its end: use the new one
    return struct.pack('<B3sB3sII', active, b'\xfe\xff\xff', kind, b'\xfe\xff\xff',
                       start, count)


def table(*entries):
    return bytes(446) + b''.join(entries).ljust(64, b'\0') + b'\x55\xaa'


def layout(size, system):
    second = (6 * MB + system + MB - 1) // MB * MB
    extended = size - 13 * MB
    settings = extended + 5 * MB
    return {
        1: (GAP, 5 * MB),
        2: (6 * MB, system),
        3: (second, system),
        5: (extended + GAP, 4 * MB),
        6: (settings + GAP, 5 * MB),
    }, extended, settings


def write_tables(path, size, parts, extended, settings):
    with open(path, 'wb') as f:
        f.truncate(size * SECTOR)
        f.write(table(entry(0x83, *parts[1], active=0x80), entry(0x83, *parts[2]),
                      entry(0x83, *parts[3]), entry(5, extended, size - extended)))
        f.seek(extended * SECTOR)
        f.write(table(entry(0x83, GAP, parts[5][1]),
                      entry(5, settings - extended, 6 * MB)))
        f.seek(settings * SECTOR)
        f.write(table(entry(0x83, GAP, parts[6][1])))


def make_fs(path, start, count, top=None):
    command = ['mke2fs', '-q', '-F', '-t', 'ext2', '-m0', '-b', '1024', '-I', '128',
               '-O', 'none,filetype,sparse_super', '-E', 'offset=%d' % (start * SECTOR)]
    if top:
        command += ['-d', top]
    subprocess.run(command + [path, str(count // 2)], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main():
    path, size, system, boot = (sys.argv[1], int(sys.argv[2]) * MB,
                                int(sys.argv[3]), sys.argv[4])
    parts, extended, settings = layout(size, system)
    write_tables(path, size, parts, extended, settings)
    with tempfile.TemporaryDirectory(dir='/w') as top:
        os.chmod(top, 0o755)
        shutil.copytree(boot, top + '/boot')
        for number, (start, count) in parts.items():
            make_fs(path, start, count, top if number in (2, 3) else None)


main()
