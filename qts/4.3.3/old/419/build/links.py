#!/usr/bin/env python3
"""links.py initrd ext
Every link into /alp must lead to a file.  initrd is the mounted root of the
flash, and ext the mounted rootfs_ext, which the NAS has at /mnt/ext."""
import os
import sys

ROOT, EXT = sys.argv[1:3]
ON_EXT = "/mnt/ext"


def host(path):
    """Where a path of the NAS is on this machine."""
    if path == ON_EXT or path.startswith(ON_EXT + "/"):
        return EXT + path[len(ON_EXT):]
    return ROOT + path


def real(path, depth=0):
    """path with its links followed as the NAS does; None if it goes nowhere."""
    if depth > 20:
        return None
    done = ""
    parts = [p for p in path.split("/") if p]
    for i, name in enumerate(parts):
        done = os.path.normpath(done + "/" + name)
        if os.path.islink(host(done)):
            to = os.path.join(os.path.dirname(done), os.readlink(host(done)))
            return real("/".join([to] + parts[i + 1:]), depth + 1)
        if not os.path.lexists(host(done)):
            return None
    return done


def links(top, at):
    for d, dirs, files in os.walk(top):
        for name in dirs + files:
            path = os.path.join(d, name)
            if os.path.islink(path):
                yield at + path[len(top):], os.readlink(path)


# rootfs_ext has usr/... that the start of QTS links into /usr
bad = [(path, to) for top, at in ((ROOT, ""), (EXT, ON_EXT))
       for path, to in links(top, at)
       if to.startswith(("/alp/", "/mnt/ext/alp/")) and real(to) is None]
for path, to in bad:
    print("%s -> %s: goes nowhere" % (path, to))
sys.exit(bool(bad))
