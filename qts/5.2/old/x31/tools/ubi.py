#!/usr/bin/python3 -I
# ubi.py IMAGE OUTDIR: the volumes of a UBI image, each as one file
import os, struct, sys

src, out = sys.argv[1:]
img = open(src, "rb").read()
vid, data = struct.unpack(">II", img[16:24])
peb = next((s for s in (1 << n for n in range(14, 23)) if img[s:s + 4] == b"UBI#"), None)
if not peb or not vid < data < peb:
    sys.exit("not a UBI image")
leb = peb - data
vols, names = {}, {}
for o in range(0, len(img) - peb + 1, peb):
    v = img[o + vid:o + vid + 64]
    if img[o:o + 4] != b"UBI#" or v[:4] != b"UBI!":
        continue
    vol, lnum = struct.unpack(">II", v[8:16])
    seq = struct.unpack(">Q", v[40:48])[0]
    d = vols.setdefault(vol, {})
    if lnum not in d or d[lnum][0] < seq:
        d[lnum] = (seq, img[o + data:o + peb])
for lnum in vols.get(0x7FFFEFFF, {}):
    t = vols[0x7FFFEFFF][lnum][1]
    for i in range(128):
        r = t[i * 172:i * 172 + 172]
        n = struct.unpack(">H", r[14:16])[0]
        if 0 < n < 128:
            names[i] = r[16:16 + n].decode()
print("peb", peb, "leb", leb, names)
os.makedirs(out, exist_ok=True)
for vol, d in vols.items():
    if vol >= 0x7FFFEFFF:
        continue
    name = os.path.basename(names.get(vol, "vol%d" % vol))
    with open(os.path.join(out, name), "wb") as f:
        for l in range(max(d) + 1):
            f.write(d[l][1] if l in d else b"\xff" * leb)
    print(vol, name, len(d), "blocks")
