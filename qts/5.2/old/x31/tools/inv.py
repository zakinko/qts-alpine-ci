#!/usr/bin/python3 -I
"""inv.py TREE... : the ELF files, with the names of glibc that they want

One line for each: path<TAB>needed,...<TAB>name@version,...
"""
import os, struct, sys

def elf(path):
    with open(path, "rb") as f:
        d = f.read()
    if d[:7] != b"\x7fELF\x01\x01\x01" or struct.unpack_from("<H", d, 18)[0] != 40:
        return None
    shoff, = struct.unpack_from("<I", d, 32); es, n = struct.unpack_from("<HH", d, 46)
    if not shoff: return None
    sec = [struct.unpack_from("<10I", d, shoff + i * es) for i in range(n)]
    s = lambda o: d[o:d.index(b"\0", o)].decode("latin1")
    by = {x[1]: x for x in sec}
    if 6 not in by: return None
    dyn = by[6]; strs = sec[dyn[6]][4]
    need = []
    for o in range(dyn[4], dyn[4] + dyn[5], 8):
        t, v = struct.unpack_from("<II", d, o)
        if t == 0: break
        if t == 1: need.append(s(strs + v))
    ver = {}
    if 0x6ffffffe in by:
        x = by[0x6ffffffe]; o = x[4]; st = sec[x[6]][4]
        while True:
            _, cnt, fo, aux, nx = struct.unpack_from("<HHIII", d, o); a = o + aux
            for _ in range(cnt):
                _, _, other, nm, an = struct.unpack_from("<IHHII", d, a)
                ver[other] = s(st + nm); a += an
            if not nx: break
            o += nx
    und, dfn = [], []
    if 11 in by:
        x = by[11]; st = sec[x[6]][4]; vs = by.get(0x6fffffff)
        for i in range(1, x[5] // 16):
            nm, val, size, info, oth, shn = struct.unpack_from("<IIIBBH", d, x[4] + i * 16)
            if not nm: continue
            v = struct.unpack_from("<H", d, vs[4] + i * 2)[0] & 0x7fff if vs else 0
            t = s(st + nm)
            if shn == 0:
                und.append(t + "@" + ver.get(v, "") + ("?" if info >> 4 == 2 else ""))
            else: dfn.append(t)
    return need, und, dfn

if __name__ == "__main__":
    for top in sys.argv[1:]:
        for dp, dn, fn in os.walk(top):
            for f in fn:
                p = os.path.join(dp, f)
                if os.path.islink(p) or not os.path.isfile(p): continue
                try: e = elf(p)
                except (struct.error, ValueError, IndexError): print("bad", p, file=sys.stderr); continue
                if e: print("%s\t%s\t%s\t%s" % (p, ",".join(e[0]), ",".join(e[1]), ",".join(e[2])))
