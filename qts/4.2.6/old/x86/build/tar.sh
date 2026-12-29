#!/bin/sh
# tar.sh: inside the Alpine x86 build chroot, build the tar that follows the links of QTS to directories.
# Needs acl-dev, and in /src the source and the patch of Alpine 3.25 and tar-keep-directory-symlink.patch.
set -e
V=1.35
cd /src
rm -rf tar-$V; tar xJf tar-$V.tar.xz; cd tar-$V
for p in ignore-apk-tools-checksums tar-keep-directory-symlink; do patch -p1 < ../$p.patch; done
export CFLAGS="-Os -fstack-clash-protection -Wformat -Werror=format-security -march=i486 -mtune=generic"
export LDFLAGS="-Wl,--as-needed -Wl,-z,now"
gl_cv_func_gettimeofday_clobber=no gl_cv_func_tzset_clobber=no FORCE_UNSAFE_CONFIGURE=1 \
./configure --build=i586-alpine-linux-musl --host=i586-alpine-linux-musl --prefix=/usr --sysconfdir=/etc --disable-nls
make -j2
mkdir -p /out/tar; install -s -m 755 src/tar /out/tar/tar

# a link to a directory survives, and what is in the archive lands behind it
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT; cd "$t"
mkdir -p a/home/x b/disk; echo 1 > a/home/x/f; ln -s disk b/home
/out/tar/tar cf a.tar -C a home; /out/tar/tar xf a.tar -C b
[ -L b/home ] && [ "$(cat b/disk/x/f)" = 1 ] && echo "link kept"
