#!/bin/sh
#
# binfmt.sh: programs for ARM run on this machine by qemu-arm, as in
# old/419/vm/arm.sh

set -eu
b=/proc/sys/fs/binfmt_misc
[ -e $b/register ] || mount -t binfmt_misc none $b
[ ! -e $b/qemu-arm ] || exit 0
# F: the kernel keeps the interpreter open, so it is there in a chroot as well
printf '%s' ':qemu-arm:M::\x7fELF\x01\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x28\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/usr/bin/qemu-arm:F' \
    > $b/register
