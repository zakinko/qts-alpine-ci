#!/usr/bin/env python3
#
# guest.py PORT SECONDS < script: run a script in the VM, over the shell on its
# serial port
#
# Prints what the script prints and exits with its status, or with 124 when it
# takes longer, after what it has printed so far.  The script goes over in
# base64, one line at a time, and is not printed: it may have the password of
# the test in it.

import base64
import os
import re
import socket
import sys
import time

FILE = b'/root/citest'


def new_mark():
    return b'MARK' + os.urandom(6).hex().encode()


class Console:
    def __init__(self, port, seconds):
        self.end = time.time() + seconds
        self.data = b''
        self.sock = socket.create_connection(('127.0.0.1', port), 10)
        self.sock.settimeout(1)

    def wait(self, pattern):
        """Return what comes before pattern, and the match."""
        while time.time() < self.end:
            found = re.search(pattern, self.data)
            if found:
                before = self.data[:found.start()]
                self.data = self.data[found.end():]
                return before, found
            try:
                more = self.sock.recv(65536)
            except socket.timeout:
                continue
            if not more:
                raise ConnectionError('the console is closed')
            self.data += more
        raise TimeoutError('no answer in time')

    def line(self, text):
        # the echo of the line has the quotes in it, the answer has not
        mark = new_mark()
        self.sock.sendall(b' %s; echo %s""%s\n' % (text, mark[:4], mark[4:]))
        self.wait(mark)


def connect(port, seconds):
    """QEMU sometimes drops a new connection to a serial port; ask again."""
    for _ in range(10):
        try:
            con = Console(port, seconds)
            con.sock.sendall(b'\n')
            con.line(b'umask 077; : > ' + FILE)
            return con
        except ConnectionError:
            time.sleep(5)
    sys.exit('guest.py: no connection to the console')


def show(data):
    sys.stdout.write(data.decode('utf-8', 'replace').replace('\r', ''))
    sys.stdout.flush()


def give_up(error):
    print('guest.py: %s' % error, file=sys.stderr)
    sys.exit(124 if isinstance(error, TimeoutError) else 1)


def send(con, script):
    """The echo of this may have the password in it, so do not show it."""
    # lines of 76, because the openssl of QTS 4 reads no longer ones
    lines = base64.encodebytes(script).split()
    for i in range(0, len(lines), 8):
        con.line(b"printf '%s\\n' '" + b"' '".join(lines[i:i + 8]) + b"' >> " + FILE)
    con.line(b'openssl base64 -d -in ' + FILE + b' -out ' + FILE + b'.sh')


def main():
    port, seconds = int(sys.argv[1]), float(sys.argv[2])
    script = sys.stdin.buffer.read()
    begin, end = new_mark(), new_mark()
    try:
        con = connect(port, seconds)
        send(con, script)
        con.sock.sendall(b' echo %s""%s; sh %s.sh < /dev/null 2>&1; echo %s""%s$?.\n'
                         % (begin[:4], begin[4:], FILE, end[:4], end[4:]))
        con.wait(begin + b'\r?\n')
    except OSError as error:
        give_up(error)
    try:
        out, found = con.wait(end + rb'(\d+)\.')
    except OSError as error:
        show(con.data)
        give_up(error)
    show(out)
    con.line(b': > ' + FILE + b'; : > ' + FILE + b'.sh')
    sys.exit(int(found.group(1)))


main()
