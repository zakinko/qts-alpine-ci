#!/usr/bin/python3 -I
# unq.py QPKG.bin OUTDIR: control.tar.gz and data.tar.gz of a self-extracting QPKG
import io, os, re, sys, tarfile, zlib
d = open(sys.argv[1], "rb").read(); out = sys.argv[2]
pos = 0; n = 0
while True:
    i = d.find(b"\x1f\x8b\x08", pos)
    if i < 0: break
    try:
        z = zlib.decompressobj(31); b = z.decompress(d[i:])
        if not z.eof or len(b) < 512: raise zlib.error
        t = tarfile.open(fileobj=io.BytesIO(b)); sub = os.path.join(out, "p%d" % n)
        t.extractall(sub, filter="tar"); n += 1; pos = len(d) - len(z.unused_data)
    except (zlib.error, tarfile.TarError) as e: pos = i + 3
print(os.path.basename(sys.argv[1]), n)
