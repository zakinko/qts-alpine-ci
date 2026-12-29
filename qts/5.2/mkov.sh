#!/bin/sh
# mkov.sh INITRAMFS CONF OUT [ROOTFS2.tgz]
# The initrd that stands in for what the virt machine does not have.  Linux
# unpacks it over the initramfs of the kernel, so the image under test stays as
# it is.  INITRAMFS is the one of the kernel, unpacked, and CONF the name of a
# model_*.conf in it: the board normally tells its model with an EEPROM.
set -eu
ird=$1 conf=$2 out=$3 rootfs2=${4:-}
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
chmod 755 "$t"		# it becomes /
mkdir -p "$t/etc/init.d" "$t/dev" "$t/root"
cp "$ird/etc/$conf" "$t/etc/model.conf"
[ -z "$rootfs2" ] || cp "$rootfs2" "$t/rootfs2.tgz"	# the NAND flash has it
date -u '+%Y-%m-%d %H:%M:%S' > "$t/date"		# no clock with a battery
cat > "$t/init" <<'I'
#!/bin/busybox_1.19.4 sh
# as the init of the firmware does it, but without the parts of the board
/bin/busybox_1.19.4 date -u -s "$(cat /date)"
rm -f /date
root=/qts
mkdir $root
mount -t tmpfs -o mode=0755,size=400M none $root
mount -t proc none /proc		# for the tar of Alpine, see tree.sh
tar --one-file-system --exclude=./rootfs2.tgz --exclude=./qts --exclude=./init -cf - . |
    tar -xf - -C $root
[ ! -f /rootfs2.tgz ] || tar xzf /rootfs2.tgz -C $root
umount /proc
for f in sysfs:sys devtmpfs:dev; do
	mount -t ${f%:*} none $root/${f#*:}
done
# the network card of run.py; QTS loads this driver only on a virtual machine
for m in virtio virtio_ring virtio_pci virtio_net; do
	/bin/busybox_1.19.4 insmod $root/lib/modules/4.2.8/$m.ko
done
# Nobody answers at the port of the microcontroller, and QTS waits for minutes
# each time it asks.  Without the device it goes on at once.
rm -f $root/dev/ttyS1
exec switch_root $root /sbin/init
I
# a root shell on the UART that the kernel does not use as a console
cat > "$t/root/peek.sh" <<'I'
#!/bin/sh
while :; do /bin/sh < /dev/ttyAMA0 > /dev/ttyAMA0 2>&1; sleep 1; done
I
chmod 755 "$t/init" "$t/root/peek.sh"
sed 's,^ln -sf /bin/busybox /sbin/bootchartd$,/root/peek.sh \&,' \
    "$ird/etc/init.d/rcS" > "$t/etc/init.d/rcS"
grep -q '^/root/peek.sh &$' "$t/etc/init.d/rcS"
chmod 755 "$t/etc/init.d/rcS"
(cd "$t" && find . | cpio -o -H newc 2>/dev/null) | gzip -1 > "$out"
