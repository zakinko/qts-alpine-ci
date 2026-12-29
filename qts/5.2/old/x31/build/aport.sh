#!/bin/sh
# aport.sh APORT SYSROOT OUT
# Make an aport of old/x31/aports or old/419/aports for armv7, on any x86_64
# Alpine with clang and lld: without a chroot, QEMU for the whole system or a GCC
# for ARM.  SYSROOT is an Alpine for armv7 with gcc (for libgcc.a and crtbegin.o) and with what the
# aport has in makedepends_host.  OUT gets what package() installs.  Patches
# that are not in this repository come from the aports of Alpine; the sums of
# the aport hold for them all.
#
# QEMU_ARM is a qemu-arm for the tests that an aport runs while it is made, and
# J the number of jobs.
set -eu
name=$1 sys=$(cd "$2" && pwd) out=$3
top=$(cd "$(dirname "$0")/../../.." && pwd)
aport=$top/old/419/aports/$name
[ ! -d "$top/old/x31/aports/$name" ] || aport=$top/old/x31/aports/$name
aports=https://raw.githubusercontent.com/alpinelinux/aports/3.25-stable
CHOST=armv7-alpine-linux-musleabihf
CBUILD=x86_64-alpine-linux-musl
CBUILDROOT=$sys
CARCH=armv7
mkdir -p "$out"
work=$(cd "$out" && pwd).work
pkgdir=$(cd "$out" && pwd)
srcdir=$work/src
rm -rf "$work"
mkdir -p "$work/bin" "$srcdir"

die()
{
	echo "aport.sh: $*" >&2
	exit 1
}

# the compiler: clang under the names that a cross GCC would have
flags="--target=$CHOST --sysroot=$sys -march=armv7-a -mfpu=vfpv3-d16 -mfloat-abi=hard -mthumb"
for c in gcc:clang cc:clang g++:clang++ c++:clang++ cpp:clang-cpp; do
	printf '#!/bin/sh\nexec %s %s -Qunused-arguments -fuse-ld=lld "$@"\n' \
	    "${c#*:}" "$flags" > "$work/bin/$CHOST-${c%%:*}"
done
printf '#!/bin/sh\nexec ld.lld "$@"\n' > "$work/bin/$CHOST-ld"
for t in ar nm ranlib strip objcopy objdump readelf; do
	printf '#!/bin/sh\nexec llvm-%s "$@"\n' $t > "$work/bin/$CHOST-$t"
done
# the aports of old/419 ask for the CPU and the kernel of the TS-419
cat > "$work/bin/qemu-arm" <<EOF
#!/bin/sh
while :; do
	case \$1 in
	-cpu|-r|-L) shift 2 ;;
	*) break ;;
	esac
done
exec ${QEMU_ARM:-$(command -v qemu-arm)} -r 4.2.8 -L $sys "\$@"
EOF
cp "$work/bin/qemu-arm" "$srcdir/run"
# Samba makes two programs for its own use with the compiler of the NAS, and
# runs them.  Put a script in their place that runs them in QEMU.
mv "$work/bin/$CHOST-cc" "$work/bin/$CHOST-clang"
cat > "$work/bin/$CHOST-cc" <<EOF
#!/bin/sh
$work/bin/$CHOST-clang "\$@" || exit
for a; do
	a=\${a#-o}
	case \$a in
	*/compile_et|*/asn1_compile)
		[ -x "\$a" ] && [ ! -e "\$a.arm" ] || continue
		mv "\$a" "\$a.arm"
		printf '#!/bin/sh\nexec $srcdir/run %s "\$@"\n' \
		    "\$(realpath "\$a.arm")" > "\$a"
		chmod 755 "\$a" ;;
	esac
done
EOF
chmod 755 "$work"/bin/* "$srcdir/run"
export PATH="$work/bin:$PATH" CHOST CBUILD CBUILDROOT CARCH
export CC=$CHOST-cc CXX=$CHOST-g++ LD=$CHOST-ld AR=$CHOST-ar NM=$CHOST-nm
export RANLIB=$CHOST-ranlib STRIP=$CHOST-strip OBJDUMP=$CHOST-objdump
export HOSTCC="${HOSTCC:-cc}" CC_FOR_BUILD="${HOSTCC:-cc}"
export CFLAGS="-Os -g0 -fstack-protector-strong -D_FORTIFY_SOURCE=2 -Wformat -Werror=format-security -Wno-error=format-nonliteral"
export CXXFLAGS="$CFLAGS" CPPFLAGS=
export LDFLAGS="-Wl,--as-needed,-O1,--sort-common -Wl,-z,relro,-z,now -Wl,--undefined-version"
export PKG_CONFIG_SYSROOT_DIR="$sys" PKG_CONFIG_LIBDIR="$sys/usr/lib/pkgconfig:$sys/usr/share/pkgconfig"
# nss.h of musl-nscd-dev, for Samba, makes rpcbind think that libc is glibc
export ac_cv_header_nss_h=no
# and nfs-utils would run one that it has made for the NAS
export RPCGEN=$(command -v rpcgen)
export MAKEFLAGS="-j${J:-$(nproc)}"

default_prepare()
{
	local f
	cd "$builddir"
	for f in $source; do
		case $f in
		*.patch) patch -s -p1 -N -i "$srcdir/${f##*/}" || die "${f##*/} does not fit" ;;
		esac
	done
	find . \( -name config.sub -o -name config.guess \) -exec chmod 755 {} +
}

prepare()
{
	default_prepare
}

abuild_meson()
{
	cat > "$work/cross" <<-EOF
	[binaries]
	c = '$CC'
	cpp = '$CXX'
	ar = '$AR'
	strip = '$STRIP'
	pkg-config = 'pkg-config'
	exe_wrapper = '$srcdir/run'
	[properties]
	sys_root = '$sys'
	pkg_config_libdir = '$sys/usr/lib/pkgconfig'
	needs_exe_wrapper = true
	[host_machine]
	system = 'linux'
	cpu_family = 'arm'
	cpu = 'armv7'
	endian = 'little'
	EOF
	meson setup --prefix=/usr --libdir=lib --libexecdir=libexec \
	    --sysconfdir=/etc --wrap-mode=nodownload --buildtype=plain \
	    --cross-file "$work/cross" "$@"
}

# get FILE ALPINE_NAME: a file of the aport, wherever it is kept
get()
{
	local d
	for d in "$aport" "$top/old/419/aports/$name" "$top/old/419/patches/$name" "$top/old/x86/patches" "$top/old/x86/nfs" "$top/old/x86/ntlm"; do
		[ ! -f "$d/$1" ] || { cp "$d/$1" "$srcdir/$1"; return; }
	done
	for d in main community; do
		! wget -q -O "$srcdir/$1" "$aports/$d/$2/$1" 2> /dev/null || return 0
	done
	die "no $1"
}

sed 's/abuild-meson/abuild_meson/' "$aport/APKBUILD" > "$work/APKBUILD"
builddir=
. "$work/APKBUILD"
[ -n "$builddir" ] || builddir=$srcdir/$pkgname-$pkgver
# the aport of Alpine that ours comes from
case $name in
nfs-qts) from=nfs-utils ;;
*) from=${name%-qts} ;;
esac
for f in $source; do
	case $f in
	*://*) wget -q -O "$srcdir/${f##*/}" "$f" || die "$f" ;;
	*) get "$f" $from ;;
	esac
done
cd "$srcdir"
printf '%s\n' "$sha512sums" | sed '/^[[:space:]]*$/d' > "$work/sums"
sha512sum -c "$work/sums" > /dev/null || die "a wrong sum"
for f in $source; do
	case $f in
	*.tar.*) tar xf "${f##*/}" ;;
	esac
done
(prepare)
(cd "$builddir" && build)
(cd "$builddir" && package)
# old/x86/nss/build.sh makes the module for the programs of glibc from these,
# later, with the glibc of the firmware
if [ -d "$builddir/nsswitch" ]; then
	mkdir -p "$pkgdir/src/lib/util"
	cp -R "$builddir/nsswitch" "$pkgdir/src/"
	cp "$builddir/lib/util/dlinklist.h" "$pkgdir/src/lib/util/"
fi
find "$pkgdir" -type f | while read -r f; do
	[ "$(head -c 4 "$f" | od -An -tx1 | tr -d ' ')" != 7f454c46 ] ||
	    $STRIP --strip-unneeded "$f"
done
find "$pkgdir" -name '*.la' -exec rm {} +
rm -rf "$work"
