# 7z.sh [DIR]: DIR/7z = the 7z of Alpine, built with RAR
#
# File Station extracts .rar with 7z, and the package of Alpine leaves RAR
# out because of its license.  Take the package's recipe without DISABLE_RAR.
set -eu; ver=26.06; rel=3.25-stable; d=${1:-${W:-/w}/7zs}
aports=https://raw.githubusercontent.com/alpinelinux/aports/$rel
mkdir -p $d; cd $d
for r in main community; do wget -q -O APKBUILD $aports/$r/7zip/APKBUILD && break; done
for p in flags musl; do wget -q -O 7-zip-$p.patch $aports/$r/7zip/7-zip-$p.patch; done
f=7z$(echo $ver | tr -d .)-src.tar.xz
wget -q -O $f https://github.com/ip7z/7zip/releases/download/$ver/$f
sed -n '/^sha512sums="/,/^"/p' APKBUILD | sed '1d;$d' | sha512sum -c
rm -rf src; mkdir src; tar xJf $f -C src; cd src
for p in flags musl; do patch -p1 --binary -i ../7-zip-$p.patch; done
cd CPP/7zip/Bundles/Alone2; mkdir -p b/g
make -j4 -f ../../cmpl_gcc.mak CC="gcc -O2 -D_GNU_SOURCE" CXX="g++ -O2 -D_GNU_SOURCE" > $d/make.log 2>&1
strip -o $d/7z b/g/7zz; $d/7z i | grep -c Rar
