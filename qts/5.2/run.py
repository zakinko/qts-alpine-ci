#!/usr/bin/python3 -I
"""run.py DIR [QEMU OPTION]...: the NAS in QEMU

The kernel of QNAP on the "virt" machine, with the disks where a TS-231K has
them.  DIR has zImage and v.dtb of kimage.py and mkdts.py, ov.gz of mkov.sh, d1.img
and d2.img.  The sockets ser (console), mcu (the microcontroller) and mon (monitor of QEMU)
are made there, and the file log has what the console says.  From PORT on, the
ports of this host go to 8080 22 445 443 21 2049 80 548 111 of the NAS, and the
one after them is a root shell, for ci/guest.py.

The PCI driver of the SoC takes the interrupt of a device from its config space,
where the boot loader leaves it, and does not know of I/O ports.  So this writes
both, before the first instruction runs.

The network card is a virtio one, and mkov.sh loads its driver.  QTS would load
the one of e1000e by itself, but with that card and this kernel some transfers
of 5 MB to the NAS stop on the way, also without anything of QTS: 3 of 8, and
none of 43 with virtio.
"""
import os
import socket
import subprocess
import sys
import time

ECAM, PIO = 0x3f000000, 0x3eff0000
INTX = 20                       # the first one, see mkdts.py
PORTS = (8080, 22, 445, 443, 21, 2049, 80, 548, 111)
NIC, MCU, CON, AHCI = 1, 6, 5, 9


def options(argv):
    port = int(os.environ.get("PORT", 19100))
    fwd = "".join(",hostfwd=tcp:127.0.0.1:%d-:%d" % (port + i, p)
                  for i, p in enumerate(PORTS))
    opts = [os.environ.get("QEMU", "qemu-system-arm"),
            "-M", "virt,highmem=off,gic-version=2", "-cpu", "cortex-a15",
            "-m", os.environ.get("MEM", "1024"), "-S", "-display", "none", "-no-reboot",
            "-monitor", "unix:mon,server=on,wait=off",
            "-qtest", "unix:qt,server=on,wait=off", "-qtest-log", "none",
            "-kernel", "zImage", "-dtb", "v.dtb", "-initrd", "ov.gz",
            "-serial", "tcp:127.0.0.1:%d,server=on,wait=off" % (port + len(PORTS)),
            "-chardev", "socket,id=con,path=ser,server=on,wait=off,logfile=log",
            "-chardev", "socket,id=mcu,path=mcu,server=on,wait=off",
            "-device", "pci-serial,addr=%d,chardev=con" % CON,
            "-device", "pci-serial,addr=%d,chardev=mcu" % MCU,
            "-device", "ich9-ahci,id=ah,addr=%d" % AHCI,
            "-device", "virtio-net-pci,addr=%d,netdev=n0,mac=52:54:00:13:1f:01,romfile=" % NIC,
            "-netdev", "user,id=n0" + fwd]
    for i in (1, 2):
        if os.path.exists("d%d.img" % i):
            opts += ["-drive", "if=none,id=d%d,format=raw,cache=unsafe,discard=unmap,"
                               "file=d%d.img" % (i, i),
                     "-device", "ide-hd,drive=d%d,bus=ah.%d,serial=TEST000%d" % (i, i - 1, i)]
    return opts + argv


def connect(path):
    for _ in range(100):
        s = socket.socket(socket.AF_UNIX)
        try:
            s.connect(path)
            return s
        except OSError:
            s.close()
            time.sleep(0.1)
    sys.exit("run.py: QEMU does not answer on " + path)


def firmware():
    """What the boot loader leaves in the config space."""
    writes = []
    for slot in (NIC, CON, MCU, AHCI):
        writes.append("writeb 0x%x 0x%x" % (ECAM + (slot << 15) + 0x3c, INTX + slot % 4))
    for slot, at in ((CON, 0x1000), (MCU, 0x1008)):
        writes.append("writel 0x%x 0x%x" % (ECAM + (slot << 15) + 0x10, at))
        writes.append("writew 0x%x 1" % (ECAM + (slot << 15) + 4))
    s = connect("qt")
    f = s.makefile("r")
    for w in writes:
        s.sendall(w.encode() + b"\n")
        if not f.readline().startswith("OK"):
            sys.exit("run.py: " + w)
    s.close()


def wait(qemu, end):
    """The board is reset by its microcontroller, so here the kernel says that
    it could not, and halts."""
    while time.time() < end:
        try:
            return qemu.wait(2)
        except subprocess.TimeoutExpired:
            pass
        with open("log", "rb") as f:
            f.seek(max(0, os.path.getsize("log") - 400))
            if b"System halted" in f.read():
                return 0
    return 1


def main():
    os.chdir(sys.argv[1])
    for name in ("ser", "mcu", "mon", "qt"):
        if os.path.exists(name):
            os.unlink(name)
    qemu = subprocess.Popen(options(sys.argv[2:]))
    with open("pid", "w") as f:
        f.write("%d\n" % qemu.pid)
    try:
        firmware()
        s = connect("mon")
        s.sendall(b"cont\n")
        time.sleep(0.5)
        s.close()
        rc = wait(qemu, time.time() + float(os.environ.get("TIME", 14400)))
    finally:
        qemu.kill()
        qemu.wait()
    sys.exit(rc)


if __name__ == "__main__":
    main()
