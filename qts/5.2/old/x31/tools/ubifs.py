#!/usr/bin/python3 -I
# ubifs.py IMAGE [OUTDIR]: list or unpack a clean UBIFS image
import ctypes, ctypes.util, os, stat, struct, sys, zlib

img = open(sys.argv[1], "rb").read()
out = sys.argv[2] if len(sys.argv) > 2 else None
inos, dents, datas = {}, {}, {}
kinds = {}
pos = 0
while pos + 24 <= len(img):
    if img[pos:pos + 4] != b"\x31\x18\x10\x06":
        pos += 8
        continue
    crc, sq, ln, typ = struct.unpack("<IQIB", img[pos + 4:pos + 21])
    if ln < 24 or pos + ln > len(img):
        pos += 8
        continue
    if zlib.crc32(img[pos + 8:pos + ln], 0) ^ 0xFFFFFFFF != crc:
        pos += 8
        continue
    b = pos + 24
    if typ == 0:
        ino = struct.unpack("<I", img[b:b + 4])[0]
        if ino not in inos or inos[ino][0] < sq:
            inos[ino] = (sq, pos, ln)
    elif typ == 1:
        ino, key = struct.unpack("<II", img[b:b + 8])
        blk = key & 0x1FFFFFFF
        if (ino, blk) not in datas or datas[ino, blk][0] < sq:
            size, compr = struct.unpack("<IH", img[b + 16:b + 22])
            datas[ino, blk] = (sq, b + 24, pos + ln, size, compr)
            kinds[compr] = kinds.get(compr, 0) + 1
    elif typ == 2:
        pino = struct.unpack("<I", img[b:b + 4])[0]
        inum, _, t, nlen = struct.unpack("<QBBH", img[b + 16:b + 28])
        name = img[b + 32:b + 32 + nlen]
        if (pino, name) not in dents or dents[pino, name][0] < sq:
            dents[pino, name] = (sq, inum)
    pos += (ln + 7) & ~7
print("inodes", len(inos), "names", len(dents), "blocks", len(datas), "compression", kinds)

lzo = None
def expand(d):
    global lzo
    _, a, e, size, c = d
    raw = img[a:e]
    if c == 0:
        return raw
    if c == 2:
        return zlib.decompress(raw, -15)
    if c == 1:
        if not lzo:
            lzo = ctypes.CDLL("liblzo2.so.2")
        buf = ctypes.create_string_buffer(size)
        n = ctypes.c_ulong(size)
        r = lzo.lzo1x_decompress_safe(raw, ctypes.c_ulong(len(raw)), buf, ctypes.byref(n), None)
        if r:
            sys.exit("lzo %d" % r)
        return buf.raw[:n.value]
    sys.exit("compression %d" % c)

kids, blocks = {}, {}
for (p, name), (_, i) in dents.items():
    if i:
        kids.setdefault(p, []).append((name, i))
for i, b in datas:
    blocks.setdefault(i, []).append(b)
first = {}
def walk(i, path):
    for name, n in sorted(kids.get(i, [])):
        if b"/" in name or name in (b".", b".."):
            sys.exit("bad name")
        p = path + b"/" + name
        _, a, ln = inos[n]
        size = struct.unpack("<Q", img[a + 24 + 24:a + 24 + 32])[0]
        uid, gid, mode = struct.unpack("<III", img[a + 24 + 72:a + 24 + 84])
        dlen = struct.unpack("<I", img[a + 24 + 92:a + 24 + 96])[0]
        inl = img[a + 160:a + 160 + dlen]
        if not out:
            print("%06o %d:%d %10d %s %s" % (mode, uid, gid, size, p.decode(errors="replace"), inl.decode() if stat.S_ISLNK(mode) else ""))
        elif n in first:
            os.link(first[n], p)
            continue
        elif stat.S_ISDIR(mode):
            os.makedirs(p, exist_ok=True)
        elif stat.S_ISLNK(mode):
            os.symlink(inl, p)
        elif stat.S_ISREG(mode):
            with open(p, "wb") as f:
                for b in sorted(blocks.get(n, [])):
                    f.seek(b * 4096)
                    f.write(expand(datas[n, b]))
                f.truncate(size)
        elif stat.S_ISBLK(mode) or stat.S_ISCHR(mode):
            os.mknod(p, mode, struct.unpack("<I", (inl + b"\0\0\0\0")[:4])[0])
        if out:
            first[n] = p
            os.lchown(p, uid, gid)
            if not stat.S_ISLNK(mode):
                os.chmod(p, mode & 0o7777)
        if stat.S_ISDIR(mode):
            walk(n, p)
walk(1, (out or "").encode())
