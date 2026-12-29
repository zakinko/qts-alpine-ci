#!/bin/sh
# pidof.sh: inside the Alpine x86 build chroot, build /src/pidof.c into /out/pidof
set -e
mkdir -p /out/pidof
cc -Os -march=i486 -D_FILE_OFFSET_BITS=64 -Wall -Wextra -Wconversion -Wshadow -Werror -o /out/pidof/pidof /src/pidof.c
strip /out/pidof/pidof
