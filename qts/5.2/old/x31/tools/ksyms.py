#!/usr/bin/python3 -I
# ksyms.py VMLINUX_RAW BASE: System.map out of the kallsyms tables of a 32-bit kernel
import re, struct, sys
d = open(sys.argv[1], "rb").read()
base = int(sys.argv[2], 16)
n = len(d) // 4
w = struct.unpack("<%dI" % n, d[:n * 4])
# kallsyms_addresses: the longest run that does not go down, inside of the kernel
best = (0, 0); start = 0
for i in range(1, n):
    if not (w[i] >= w[i - 1] and base <= w[i] < base + len(d) + 0x2000000):
        if i - start > best[0]: best = (i - start, start)
        start = i
cnt, at = best
i = at + cnt
while w[i] == 0: i += 1
# the count may sit right after
for k in range(at + cnt - 4, at + cnt + 80):
    if abs(w[k] - cnt) < 8 : num, i = w[k], k + 1; break
off = i * 4
while d[off] == 0: off += 1
p = off; pos = []
for _ in range(num):
    pos.append(p); p += d[p] + 1
# markers, then the token table
p = (p + 3) & ~3
marks = (num + 255) // 256
while struct.unpack("<I", d[p:p+4])[0] != 0 or struct.unpack("<I", d[p+4:p+8])[0] != pos[256] - off: p += 4
p += marks * 4
while d[p] == 0: p += 1
tok = []; q = p
for _ in range(256):
    e = d.index(b"\0", q); tok.append(d[q:e].decode("latin1")); q = e + 1
first = at + cnt - (0)
addrs = None
for s in range(at - 8, at + 8):
    pass
end = i - 1
while w[end - 1] == 0: end -= 1
addrs = w[end - num:end]
for a, o in zip(addrs, pos):
    print("%08x %s" % (a, "".join(tok[b] for b in d[o + 1:o + 1 + d[o]])))
