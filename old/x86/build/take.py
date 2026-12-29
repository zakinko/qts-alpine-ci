#!/usr/bin/python3 -I
# take.py [-L DIR]... ROOT OUT PATH...: copy programs of an Alpine tree to OUT/alp, with the libraries they need.
# ROOT is a tree made by apk. PATH is relative to it. Symbolic links are followed inside the tree
# and kept as they are named, so that an applet or a soname still resolves.
# take.py -n OWNLIB ROOT FILE...: only print the libraries of ROOT that programs built apart from it need;
# what is in OWNLIB came with them.
# take.py -c DIR...: check that every library which the programs and the modules under the DIRs need is there,
# in the lib or usr/lib of one of them or beside the file itself.
# DIR is one more place in ROOT where a library may be, for a program with an rpath.
import os, shutil, struct, sys


def needed(path):
    """The DT_NEEDED names of a 32 bit little endian ELF file, or nothing for any other file."""
    d = open(path, 'rb').read()
    if len(d) < 52 or d[:6] != b'\x7fELF\x01\x01':
        return []
    phoff, = struct.unpack_from('<I', d, 28)
    phentsize, phnum = struct.unpack_from('<HH', d, 42)
    loads, dyn = [], None
    for i in range(phnum):
        t, off, va, _, fsz = struct.unpack_from('<5I', d, phoff + i * phentsize)
        if t == 1:
            loads.append((va, off, fsz))
        elif t == 2:
            dyn = (off, fsz)
    if dyn is None:
        return []
    tags = [struct.unpack_from('<iI', d, dyn[0] + o) for o in range(0, dyn[1] - 7, 8)]
    str_va = next((v for t, v in tags if t == 5), None)
    base = next(off + str_va - va for va, off, sz in loads if va <= str_va < va + sz)
    names = [d[base + v:d.index(b'\0', base + v)].decode() for t, v in tags if t == 1]
    return [n for n in names if not n.startswith('libc.musl-')]


def resolve(root, path):
    """Follow links inside root. Refuse a link that leaves it."""
    for _ in range(20):
        full = os.path.join(root, path)
        if not os.path.islink(full):
            return path
        to = os.readlink(full)
        to = to.lstrip('/') if to.startswith('/') else os.path.join(os.path.dirname(path), to)
        path = os.path.normpath(to)
        if path.startswith('..'):
            break
    sys.exit(f'bad link: {path}')


def find(root, name, dirs):
    for d in dirs:
        if os.path.lexists(os.path.join(root, d, name)):
            return os.path.join(d, name)
    return None


def list_needed(own, root, files):
    names = {n for f in files for n in needed(f)}
    for n in sorted(names):
        if os.path.lexists(os.path.join(own, n)):
            continue
        path = find(root, n, ('usr/lib', 'lib'))
        if path is None:
            sys.exit(f'no {n}')
        print(path)


def check(dirs):
    libs = {n for d in dirs for sub in ('lib', 'usr/lib')
            if os.path.isdir(os.path.join(d, sub)) for n in os.listdir(os.path.join(d, sub))}
    bad = False
    for d in dirs:
        for at, _, names in os.walk(d):
            for name in names:
                path = os.path.join(at, name)
                if os.path.islink(path) or not os.path.isfile(path):
                    continue
                need = needed(path)
                if 'libc.so.6' in need:         # one of ours for the libraries of QTS
                    continue
                for n in need:
                    if n not in libs and n not in names:
                        print(f'{path}: no {n}', file=sys.stderr)
                        bad = True
    return bad


def main():
    extra = []
    if sys.argv[1] == '-c':
        sys.exit(check(sys.argv[2:]))
    if sys.argv[1] == '-n':
        return list_needed(sys.argv[2], sys.argv[3], sys.argv[4:])
    while sys.argv[1] == '-L':
        extra.append(sys.argv[2])
        del sys.argv[1:3]
    root, out, todo = sys.argv[1], os.path.join(sys.argv[2], 'alp'), sys.argv[3:]
    done = set()
    while todo:
        path = todo.pop()
        if path in done:
            continue
        done.add(path)
        real = resolve(root, path)
        src, dst = os.path.join(root, real), os.path.join(out, path)
        if os.path.isdir(src):
            shutil.copytree(src, dst, symlinks=True, dirs_exist_ok=True)
            continue
        if not os.path.exists(src):
            sys.exit(f'missing: {path}')
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)
        for name in needed(src):
            lib = find(root, name, ('usr/lib', 'lib', os.path.dirname(real), *extra))
            if lib is None:
                sys.exit(f'{path}: no {name}')
            todo.append(lib)


main()
