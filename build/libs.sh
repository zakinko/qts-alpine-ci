# libs.sh [DIR]: build musl and gcompat from the released sources and patches/
#
# Run it from the top of this repository.  Leaves ldmusl.new and new3.so in $W
# (/w), which tree.sh and mk2.sh put into a tree.  The musl is the one of the package of
# Alpine: its patches (security fixes too) go in before ours.
set -eu
W=${W:-/w}; top=$(pwd); d=${1:-$W/libs}
[ -d "$top/patches/musl" ] || { echo "run it from the top of the repository" >&2; exit 1; }
aports=https://raw.githubusercontent.com/alpinelinux/aports/3.25-stable/main/musl
gc=61c9e5e19037925132a788e3ea1f324e74a3e0f1
rm -rf $d; mkdir -p $d/alpine; cd $d/alpine

wget -q $aports/APKBUILD
v=$(sed -n 's/^pkgver=//p' APKBUILD)
[ "$v" = 1.2.6 ] || { echo "Alpine has musl $v now, look at patches/musl first" >&2; exit 1; }
# the list has the order in which the patches go in
sed -n '/^sha512sums="/,/^"/p' APKBUILD | sed '1d;$d' | grep '\.patch$\|\.tar\.gz$' > sums
wget -q https://musl.libc.org/releases/musl-$v.tar.gz
for p in $(awk '/\.patch$/ { print $2 }' sums); do wget -q $aports/$p; done
sha512sum -c sums

cd $d; tar xzf alpine/musl-$v.tar.gz; cd musl-$v
for p in $(awk '/\.patch$/ { print $2 }' ../alpine/sums); do patch -s -p1 -N -i ../alpine/$p; done
for p in $top/patches/musl/*.patch; do patch -s -p1 -N -F0 -i $p; done
LDFLAGS="-Wl,-soname,libc.musl-x86_64.so.1 -Wl,--as-needed,-z,relro,-z,now -Wl,-z,pack-relative-relocs" \
CFLAGS="-fstack-clash-protection -Wformat -Werror=format-security" \
    ./configure --prefix=/usr --sysconfdir=/etc --enable-debug > ../musl.log 2>&1
make -j4 >> ../musl.log 2>&1
strip -o $d/ldmusl.new lib/libc.so

# GitHub Actions does not reach the first one; the hash says that it is the same
cd $d
for u in git.adelielinux.org/adelie github.com/EmilyCSh; do
	timeout 60 git clone -q https://$u/gcompat.git && break
done
cd gcompat; git checkout -q $gc; [ "$(git rev-parse HEAD)" = $gc ]
for p in $top/patches/gcompat/*.patch; do patch -s -p1 -N -F0 -i $p; done
make CFLAGS="-O2" LDFLAGS="-Wl,--whole-archive -largp -Wl,--no-whole-archive" \
    CPPFLAGS="-DNO_BROKEN_SHADOW_SETRLIMIT" WITH_LIBUCONTEXT=1 WITH_OBSTACK=musl-obstack \
    LINKER_PATH=/lib/ld-musl-x86_64.so.1 LOADER_NAME=ld-linux-x86-64.so.2 > ../gcompat.log 2>&1
strip -o $d/new3.so libgcompat.so.0

grep -c warning: ../musl.log ../gcompat.log || true
install -m 755 $d/ldmusl.new $W/ldmusl.new; install -m 755 $d/new3.so $W/new3.so
ls -la $W/ldmusl.new $W/new3.so
