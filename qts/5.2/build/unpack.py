#!/usr/bin/env python3
#
# unpack.py ZIP DIR: the files of an official firmware of QTS, into DIR
#
# The zip has one image: a tar.gz of which the first bytes are encrypted, a
# signature from QTS 5 on, and 74 bytes that name the model.  The check is the
# one of gzip; compare the sha256 of the zip before.
#
# The cipher is PC1, which Alexander Pukall has published.  This is written new
# after the published algorithm; the length of the key and the signed chars
# were found by trying it on a firmware.  No program of QNAP was taken apart or
# copied for it.

import io
import struct
import sys
import tarfile
import zipfile

KEYS = (b'QNAPNASVERSION5', b'QNAPNASVERSION4')
MARK = b'QNAP_FW_UPDATE_IMAGE_DIGITAL_SIGNATURE'
TRAILER = 74            # "icpnas", the encrypted bytes, four fields of 16
WORDS = 7               # of the key; the last character is not used
MASK = 0xffff


def signed(c):
    return c - 256 if c > 127 else c


def decrypt(data, secret):
    """The cipher PC1 of Alexander Pukall, with the key as signed chars."""
    key = bytearray(secret.ljust(16, b'\0'))
    out = bytearray()
    state = carry = 0
    for c in data:
        inter = word = 0
        for i in range(WORDS):
            word ^= (signed(key[2 * i]) * 256 + signed(key[2 * i + 1])) & MASK
            mixed = 0x15a * word
            state = ((state + i) * 0x4e35 + mixed + carry) & MASK
            carry = mixed & MASK
            word = (word * 0x4e35 + 1) & MASK
            inter ^= word ^ state
        c ^= (inter >> 8) ^ (inter & 255)
        for i in range(len(key)):
            key[i] ^= c
        out.append(c)
    return bytes(out)


def body(image):
    """The tar.gz in the image."""
    tail = image[-TRAILER:]
    if tail[:6] != b'icpnas':
        sys.exit('unpack.py: unknown trailer')
    size = struct.unpack('<I', tail[6:10])[0]
    end = image.rfind(MARK, -65536)
    if end < 0:
        end = len(image) - TRAILER
    if not 1024 <= size <= end:
        sys.exit('unpack.py: %d encrypted bytes of %d' % (size, end))
    for key in KEYS:
        if decrypt(image[:3], key) == b'\x1f\x8b\x08':
            return decrypt(image[:size], key) + image[size:end]
    sys.exit('unpack.py: no key fits')


def main():
    if len(sys.argv) != 3:
        sys.exit('usage: unpack.py ZIP DIR')
    with zipfile.ZipFile(sys.argv[1]) as z:
        names = [n for n in z.namelist() if n.endswith('.img')]
        if len(names) != 1:
            sys.exit('unpack.py: not one image in the zip')
        data = body(z.read(names[0]))
    with tarfile.open(fileobj=io.BytesIO(data), mode='r:gz') as t:
        t.extractall(sys.argv[2])


main()
