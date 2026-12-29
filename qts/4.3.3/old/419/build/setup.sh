#!/bin/sh
# setup.sh
# Make the place where the packages for ARMv5 are built, in /o/419 of the build
# VM (Alpine 3.25, x86_64, as root).  Then, inside or outside of a terminal:
#   lk ch su b -c "boot-armel fortify-headers linux-headers musl"
set -eu
O=/o/419
here=$(cd "$(dirname "$0")" && pwd)
B=$O/bld

mkdir -p $B/etc/apk $B/o $O/pkgs $O/log
[ -d $B/etc/apk/keys ] || cp -r /etc/apk/keys /etc/apk/repositories $B/etc/apk/
# gettext-dev must not be here: gcc says !gettext-dev
apk --root $B --initdb --no-cache add alpine-base alpine-sdk abuild build-base \
    git bash python3 perl flex bison texinfo gawk gmp-dev mpfr-dev mpc1-dev \
    isl-dev zlib-dev zstd-dev qemu-arm sudo lua5.4 rsync e2fsprogs \
    e2fsprogs-extra file patchelf u-boot-tools autoconf automake libtool cmake \
    meson samurai bc linux-headers openssl-dev xz

cat > $O/ch <<'X'
#!/bin/sh
# ch cmd...   run in the build chroot, in a mount namespace of its own
exec unshare -m sh -c '
B=/o/419/bld
mount --make-rprivate / 2>/dev/null
mount -t proc proc $B/proc
mount --rbind /dev $B/dev
mount --bind /o/419 $B/o
cp /etc/resolv.conf $B/etc/resolv.conf
exec chroot $B /usr/bin/env -i HOME=/root TERM=dumb PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin "$@"' ch "$@"
X
cat > $O/lk <<'X'
#!/bin/sh
# lk cmd...  one big build at a time in this VM: hold /o/build.lock meanwhile
until mkdir /o/build.lock 2>/dev/null; do sleep 20; done
echo "419 $$ $(date)" > /o/build.lock/who
trap 'rm -f /o/build.lock/who; rmdir /o/build.lock' EXIT
trap 'exit 1' HUP INT TERM
"$@"; echo "rc=$? $(date)"
X
chmod 755 $O/ch $O/lk

cat > $B/usr/local/bin/boot-armel <<'X'
#!/bin/sh
# boot-armel pkg...   cross toolchain (once) and the named packages, for armel
export LANG_ADA=false LANG_OBJC=false LANG_GO=false LANG_FORTRAN=false \
    LANG_D=false LANG_JIT=false
export JOBS=${J:-3} REPODEST=/o/pkgs CBUILDROOT=/o/sysroot-armel
cd /o/aports/scripts && exec ./bootstrap.sh -k armel "$@"
X
chmod 755 $B/usr/local/bin/boot-armel

[ -d $O/aports ] || git clone -q --depth 1 -b 3.25-stable \
    https://gitlab.alpinelinux.org/alpine/aports.git $O/aports

$O/ch sh -c '
id b >/dev/null 2>&1 || {
	adduser -D b; addgroup b abuild
	echo "b ALL=(ALL) NOPASSWD: ALL" >> /etc/sudoers
}
mkdir -p /var/cache/distfiles /home/b/.config/abuild; chgrp abuild /var/cache/distfiles
chmod 775 /var/cache/distfiles
chown -R b:b /o/aports /o/pkgs /home/b; chown b:b /o
# bootstrap.sh still looks for the keys in the old place
ln -sfn .config/abuild /home/b/.abuild
grep -q ^DISTFILES_MIRROR /home/b/.abuild/abuild.conf 2>/dev/null ||
    echo DISTFILES_MIRROR=https://distfiles.alpinelinux.org/distfiles/v3.25 >> /home/b/.abuild/abuild.conf
# Samba runs programs that it has just made.  binfmt_misc with qemu-arm starts
# them, and they find musl and the libraries here.
ln -sfn /o/sysroot-armel/lib/ld-musl-arm.so.1 /lib/ld-musl-arm.so.1
echo /o/sysroot-armel/lib:/o/sysroot-armel/usr/lib > /etc/ld-musl-arm.path
ls /home/b/.abuild/*.rsa >/dev/null 2>&1 || su b -c "abuild-keygen -a -n -q"
cp /home/b/.abuild/*.pub /etc/apk/keys/'

sh "$here/overlay.sh"
echo "ready: $(git -c safe.directory=$O/aports -C $O/aports log -1 --format='aports %h %cd')"
