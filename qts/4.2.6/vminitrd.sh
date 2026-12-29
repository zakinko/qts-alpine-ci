#!/bin/sh
#
# vminitrd.sh INITRD OUT PRELOAD: the initrd of a firmware, for the VM
#
# The files under test stay as they are.  This adds a shell on the second
# serial port, and stands in for the parts of the board that QEMU does not
# have.  PRELOAD is made from old/439/tools/idhd.c.

set -eu
image=$(mktemp /w/initrd.XXXXXX)
m=$(mktemp -d /w/initrd.d.XXXXXX)
gzip -dc "$1" > "$image"
mount -o loop -t ext2 "$image" "$m"

# change FILE SED_SCRIPT TEXT: TEXT is there once when it is done
change()
{
	sed -i "$2" "$m/$1"
	[ "$(grep -cF "$3" "$m/$1")" = 1 ] || { echo "$1 has changed" >&2; exit 1; }
}

# replace NAME: a program of the board, by standard input
replace()
{
	cat > "$m/sbin/$1.new"
	chmod 755 "$m/sbin/$1.new"
	mv "$m/sbin/$1.new" "$m/sbin/$1"
}

change etc/init.d/rcS '2i\
(while :; do /bin/sh < /dev/ttyS1 > /dev/ttyS1 2>\&1; sleep 1; done) \&' /dev/ttyS1

# the buttons, read from ports that are not there, would be the reset button
replace gpiod <<'X'
#!/bin/sh
while :; do sleep 1000; done
X
# the microcontroller, which would not answer
replace pic_raw <<'X'
#!/bin/sh
exit 0
X

# QTS asks a disk for its serial number with a command that only the driver of
# the real controller knows.  config_util has this code in itself, and would
# take the settings on the disks for those of another NAS.
cp "$3" "$m/lib/idhd.so"
echo /lib/idhd.so > "$m/etc/ld.so.preload"
change etc/init.d/init_check.sh 's,/sbin/config_util 1$,/sbin/md9.sh,' /sbin/md9.sh
cat > "$m/sbin/md9.sh" <<'X'
#!/bin/sh
parts=
for part in /dev/sd[a-d]1; do
	/sbin/mdadm -E $part > /dev/null 2>&1 && parts="$parts $part"
done
[ -z "$parts" ] || /sbin/mdadm -A /dev/md9 $parts
X
chmod 755 "$m/sbin/md9.sh"
umount "$m"
gzip -1 < "$image" > "$2"
rmdir "$m"
rm "$image"
