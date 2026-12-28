# compat.sh TREE [7Z]: what the programs of QTS miss in the tree that tree.sh left
#
# Run it from the top of this repository, after tree.sh.  The programs are in
# packages with a signature, so change what is under them, not the programs.
set -eu
t=$1
z=${2:-${W:-/w}/7zs/7z}		# from 7z.sh
lib=$t/lib/alpine/lib

# COMP_*: python and stunnel; every user of libcrypto gets them with it.
gcc -O2 -Wall -Wextra -shared -fPIC -nostdlib -Wl,-soname,libcompstub.so.1 \
    -Wl,-z,relro,-z,now -o $lib/libcompstub.so.1 compat/libcompstub.c
strip $lib/libcompstub.so.1
readelf -d $lib/libcrypto.so.3 | grep -q libcompstub ||
    patchelf --add-needed libcompstub.so.1 --set-rpath /lib/alpine/lib \
    $lib/libcrypto.so.3

# MD4 and the other old algorithms; it must be of the same libcrypto.
mkdir -p $t/usr/lib/ossl-modules
install -m 755 /usr/lib/ossl-modules/legacy.so $t/usr/lib/ossl-modules/

# 7z with RAR (7z.sh) and with the switches of QNAP.
install -m 755 $z $t/lib/alpine/bin/7z
rm -f $t/usr/local/sbin/7z
install -m 755 wrappers/7z $t/usr/local/sbin/7z

# This one is of busybox, which wants the server list in _res; musl has none.
# QTS has the nslookup of BIND too, and its scripts want that.
ln -sf /lib/alpine/bin/nslookup $t/usr/bin/nslookup

# mdadm --detail looks at an entry of mdstat after free_mdstat (a bug of
# mdadm).  musl has given the page back by then: no details of an array while
# another one is being rebuilt.  The program ends right after it, so leave the
# list alone: the call at 0x424acd becomes a nop.
m=$t/sbin/mdadm
call=$(dd if=$m bs=1 skip=$((0x24acd)) count=5 2>/dev/null | od -An -tx1 | tr -d ' ')
case $call in
e8be8cfeff)	# with the 0x40d790 of free_mdstat
	printf '\017\037\104\000\000' |
	    dd of=$m bs=1 seek=$((0x24acd)) conv=notrunc 2>/dev/null;;
0f1f440000)
	;;
*)
	echo "another mdadm, look at Detail() in it" >&2
	exit 1;;
esac
