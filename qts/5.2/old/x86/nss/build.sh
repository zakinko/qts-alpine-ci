#!/bin/sh
# build.sh samba-source glibc-lib-dir out
# libnss_winbind.so.2 that programs of glibc load, with the protocol of our
# winbindd: the one of QTS belongs to its own Samba, and the two ends must be of
# the same version.  CC is the compiler for musl.  Its headers are used, and the
# result is linked with the glibc of QTS, which must be in glibc-lib-dir.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
src=$1 lib=$2 out=$3
CC=${CC:-cc} NM=${NM:-nm} READELF=${READELF:-readelf}

t=$(mktemp -d "$out.XXXXXX")
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/x" "$t/replace/system"
cp "$here/replace.h" "$t/replace/"
for f in filesys network passwd select; do
	echo '#include "../replace.h"' > "$t/replace/system/$f.h"
done

# crtbeginS.o, which has it, wants the start files of musl
echo 'extern void *__dso_handle __attribute__((visibility("hidden")));
void *__dso_handle = &__dso_handle;' > "$t/dso.c"
# on i386 and arm the function for thread-local variables is in the loader
ld=
for f in ld-linux.so.2 ld-linux-armhf.so.3; do
	[ ! -f "$lib/$f" ] || ld=$lib/$f
done
# musl has no nss.h.  The values are those of "Interfaces for NSS Modules" in the
# manual of glibc.
cat > "$t/replace/nss.h" <<'H'
enum nss_status {
	NSS_STATUS_TRYAGAIN = -2,
	NSS_STATUS_UNAVAIL = -1,
	NSS_STATUS_NOTFOUND = 0,
	NSS_STATUS_SUCCESS = 1,
	NSS_STATUS_RETURN = 2
};
H

$CC -std=gnu11 -Os -fPIC -shared -nostdlib -Wall -Werror \
    -Wno-unused-function -Wno-sign-compare -fvisibility=hidden \
    -fno-stack-protector -U_FORTIFY_SOURCE \
    -D_GNU_SOURCE -D_PUBLIC_ON_LINUX_=_PUBLIC_ \
    -DWINBINDD_SOCKET_DIR="\"${SOCKDIR:?}\"" \
    -I"$t/x" -I"$t/replace" -I"$src" -I"$src/nsswitch" \
    -I"$src/nsswitch/libwbclient" \
    "$src/nsswitch/winbind_nss_linux.c" "$src/nsswitch/wb_common.c" "$t/dso.c" \
    -Wl,-soname,libnss_winbind.so.2 -Wl,-z,defs -Wl,--hash-style=sysv \
    "$lib/libpthread.so.0" "$lib/libc.so.6" $ld ${LIBGCC:-} -o "$out"

# nothing of musl, and no name that only musl has
! $READELF -d "$out" | grep -q 'libc\.musl' ||
    { echo "linked with musl" >&2; exit 1; }
$NM -D "$out" | grep ' U ' | grep -v '@' | grep -v ' U __aeabi_' &&
    { echo "no version for these" >&2; exit 1; } || :
$NM -D --defined-only "$out" | grep -c ' T _nss_winbind_'
