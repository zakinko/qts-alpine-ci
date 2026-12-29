#!/bin/sh
# musl.sh OUT SYSROOT
# The musl of Alpine for armv7 with the three patches that QTS 5.2 needs, made on
# any machine that has clang and lld.  OUT gets ld-musl-armhf.so.1.  SYSROOT is
# an Alpine for armv7 with gcc and linux-headers in it; of the compiler only
# libgcc.a is used.
#
# The kernel of QTS 5.2 (4.2.8) has getrandom, and its own system calls are at
# other numbers than those of 3.4.  So the patches of old/419 and old/x86 for
# these two stay out.
set -eu
out=$1 sys=$2
top=$(cd "$(dirname "$0")/../../.." && pwd)
aports=https://raw.githubusercontent.com/alpinelinux/aports/3.25-stable/main/musl
t=armv7-alpine-linux-musleabihf
d=$(mktemp -d "$out.XXXXXX")
trap 'rm -rf "$d"' EXIT
# configure asks the linker without LDFLAGS, so clang has to find lld by itself
mkdir "$d/bin"
printf '#!/bin/sh\nexec ld.lld "$@"\n' > "$d/bin/$t-ld"
chmod 755 "$d/bin/$t-ld"
export PATH="$d/bin:$PATH"
gcc=$(ls "$sys"/usr/lib/gcc/$t/*/libgcc.a)

cd "$d"
wget -q $aports/APKBUILD
v=$(sed -n 's/^pkgver=//p' APKBUILD)
sed -n '/^sha512sums="/,/^"/p' APKBUILD | sed '1d;$d' |
    grep '\.patch$\|\.tar\.gz$' > sums
wget -q "https://musl.libc.org/releases/musl-$v.tar.gz"
for p in $(awk '/\.patch$/ { print $2 }' sums); do wget -q "$aports/$p"; done
sha512sum -c sums >&2

tar xzf "musl-$v.tar.gz"
cd "musl-$v"
for p in $(awk '/\.patch$/ { print $2 }' ../sums); do
	patch -s -p1 -N -i "../$p"
done
for p in qts-own-library-path nscd-socket-of-its-own; do
	patch -s -p1 -N -F0 -i "$top/old/419/patches/musl/$p.patch"
done
patch -s -p1 -N -F0 -i "$top/old/x31/patches/musl/qnap-syscall-numbers.patch"
CC="${CLANG:-clang} --target=$t -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=hard" \
AR=${LLVMAR:-llvm-ar} RANLIB=${LLVMRANLIB:-llvm-ranlib} LIBCC=$gcc \
CFLAGS="-mthumb" \
LDFLAGS="-Wl,-soname,libc.musl-armv7.so.1 -Wl,-z,relro,-z,now" \
    ./configure --target=$t --prefix=/usr --sysconfdir=/etc --enable-debug >&2
make -j"$(nproc)" lib/libc.so > ../log 2>&1 || { tail -30 ../log >&2; exit 1; }
${LLVMSTRIP:-llvm-strip} -o "$out" lib/libc.so
chmod 755 "$out"
ls -l "$out"
