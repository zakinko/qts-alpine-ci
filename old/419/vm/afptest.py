#!/usr/bin/env python3
"""afptest.py host port user password volume
Log in to an AFP server with DHX2, write a file, read it back and delete it.
The afpcmd of Alpine dies of an illegal instruction, so this is a client with
only what the test needs.  DSI and AFP as in the "Apple Filing Protocol
Programming Guide"; CAST-128 comes from openssl."""
import hashlib
import os
import socket
import struct
import subprocess
import sys

CLOSE, COMMAND, STATUS, OPEN, WRITE = 1, 2, 3, 4, 6         # DSI
CONTINUE = -5001                                            # kFPAuthContinue
ROOT_DIR = 2
NAME = "afptest.bin"


class Dsi:
    def __init__(self, host, port):
        self.sock = socket.create_connection((host, port), 120)
        self.serial = 0

    def recv(self, size):
        data = b""
        while len(data) < size:
            part = self.sock.recv(size - len(data))
            if not part:
                raise EOFError("the server closed the connection")
            data += part
        return data

    def call(self, command, payload=b"", offset=0):
        self.serial += 1
        self.sock.sendall(struct.pack(">BBHIII", 0, command, self.serial,
                                      offset, len(payload), 0) + payload)
        while True:
            flags, _, serial, error, size, _ = \
                struct.unpack(">BBHiII", self.recv(16))
            data = self.recv(size)
            # requests of the server (tickle, attention) are not for us
            if flags == 1 and serial == self.serial:
                return error, data

    def afp(self, payload, command=COMMAND, offset=0):
        error, data = self.call(command, payload, offset)
        if error:
            raise OSError("AFP command %d: error %d" % (payload[0], error))
        return data


def pascal(text):
    raw = text.encode()
    return bytes([len(raw)]) + raw


def cast(key, vector, data, decrypt=False):
    return subprocess.run(
        ["openssl", "enc", "-cast5-cbc", "-provider", "legacy", "-provider",
         "default", "-nopad", "-d" if decrypt else "-e", "-K", key.hex(),
         "-iv", vector.hex()], input=data, stdout=subprocess.PIPE,
        check=True).stdout


def plus_one(nonce):
    return ((int.from_bytes(nonce, "big") + 1) % (1 << 128)).to_bytes(16, "big")


def login(dsi, user, password):
    """FPLogin with the UAM "DHX2"; returns the AFP result."""
    ask = bytes([18]) + pascal("AFP3.4") + pascal("DHX2") + pascal(user)
    error, data = dsi.call(COMMAND, ask + b"\0" * (len(ask) % 2))
    if error != CONTINUE:
        return error
    ident, base, size = struct.unpack(">HIH", data[:8])
    prime = int.from_bytes(data[8:8 + size], "big")
    theirs = int.from_bytes(data[8 + size:8 + 2 * size], "big")
    secret = int.from_bytes(os.urandom(size), "big") % prime
    key = hashlib.md5(pow(theirs, secret, prime).to_bytes(size, "big")).digest()
    nonce = os.urandom(16)
    error, data = dsi.call(COMMAND, struct.pack(">BBH", 19, 0, ident) +
                           pow(base, secret, prime).to_bytes(size, "big") +
                           cast(key, b"LWallace", nonce))
    if error != CONTINUE:
        return error
    ident = struct.unpack(">H", data[:2])[0]
    plain = cast(key, b"CJalbert", data[2:34], True)
    if plain[:16] != plus_one(nonce):
        raise ValueError("the server does not know the key")
    answer = plus_one(plain[16:]) + password.encode().ljust(256, b"\0")
    return dsi.call(COMMAND, struct.pack(">BBH", 19, 0, ident) +
                    cast(key, b"LWallace", answer))[0]


def path(name):
    raw = name.encode()
    return struct.pack(">BIH", 3, 0x08000103, len(raw)) + raw


def volumes(dsi):
    """FPGetSrvrParms: the names of the volumes that this user gets."""
    data = dsi.afp(struct.pack(">BB", 16, 0))
    names, at = [], 5                       # after the time and the count
    for _ in range(data[4]):
        size = data[at + 1]                 # after the flags
        names.append(data[at + 2:at + 2 + size].decode("utf-8", "replace"))
        at += 2 + size
    return names


def put_and_get(dsi, volume):
    data = os.urandom(100000)
    ask = struct.pack(">BBH", 24, 0, 0x20) + pascal(volume)
    vol = struct.unpack(">HH", dsi.afp(ask + b"\0" * (len(ask) % 2)))[1]
    dsi.afp(struct.pack(">BBHI", 7, 0x80, vol, ROOT_DIR) + path(NAME))
    fork = struct.unpack(">HH", dsi.afp(struct.pack(
        ">BBHIHH", 26, 0, vol, ROOT_DIR, 0, 3) + path(NAME))[:4])[1]
    head = struct.pack(">BBHQQ", 61, 0, fork, 0, len(data))
    dsi.afp(head + data, WRITE, len(head))
    back = dsi.afp(struct.pack(">BBHQQ", 60, 0, fork, 0, len(data)))
    dsi.afp(struct.pack(">BBH", 4, 0, fork))
    dsi.afp(struct.pack(">BBHI", 8, 0, vol, ROOT_DIR) + path(NAME))
    return back == data


def main():
    host, port, user, password, volume = sys.argv[1:]
    error, info = Dsi(host, int(port)).call(STATUS)
    print("status: error %d, DHX2 %s, password in the clear %s" %
          (error, b"\4DHX2" in info, b"\x10Cleartxt Passwrd" in info))
    dsi = Dsi(host, int(port))
    dsi.call(OPEN)
    error = login(dsi, user, password)
    print("login: %d" % error)
    if error:
        return 1
    print("volumes: " + " ".join(volumes(dsi)))
    same = put_and_get(dsi, volume)
    print("the same data came back: %s" % same)
    try:
        dsi.call(CLOSE)
    except (OSError, EOFError):     # the server may just hang up
        pass
    return 0 if same else 1


if __name__ == "__main__":
    sys.exit(main())
