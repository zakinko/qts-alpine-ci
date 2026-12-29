#!/bin/sh
# samba.sh W: n/samba4.tbz, the samba-qts of aport.sh as the package of QTS 5.2
#
# tree.sh calls it.  W/smb4 is samba4.tbz of the firmware, unpacked.  From there
# come the script that starts it and what QTS keeps beside the programs.  The
# libraries of Alpine go to n/ext/alp, for all programs once.
#
# Not in ours: the domain controller (samba, samba-tool and its Python), the
# search of Qsirch (qooba, wspsearch) and FSRVP.  samba_third_party, 32 MB that
# installtgz.sh puts into RAM, goes with them.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
old=$here/../..
cd "$1"
W=$PWD
A=usr/local/samba
o=smb4/samba
t=n/smb
rm -rf $t
mkdir -p $t
python3 -I "$old/x86/build/take.py" -L $A/lib -L $A/lib/private \
    ar $t $(cd ar && find $A -type f)
d=$t/alp/$A

# For the programs of glibc.  installtgz.sh copies lib/libnss_win* to /usr/lib.
# The one of musl is for nscd.
mkdir -p $t/alp/usr/lib
rm -f $d/lib/libnss_wins.so*
mv $d/lib/libnss_winbind.so.2 $t/alp/usr/lib/
install -m 755 nss/libnss_winbind.so.2 $d/lib/

# take.py gives a library the name that programs ask for; the full name is a
# second copy
for f in $d/lib/*.so.*.* $d/lib/private/*.so.*.*; do
	for s in "${f%%.so.*}".so.*; do
		[ "$s" = "$f" ] || [ ! -f "$f" ] || ! cmp -s "$s" "$f" || rm "$f"
	done
done

install -m 755 $o/samba4.sh $o/setup_smb.sh $d/
python3 -I "$here/smbedit.py" $d/samba4.sh
bash -n $d/samba4.sh
install -m 755 $o/sbin/log_ratelimit.sh $d/sbin/
# samba-tool is a script for the Python of the domain controller
rm -rf $d/bin/samba-tool $d/share
cp -a $o/share $d/share
rm -rf $d/share/setup $d/share/samba/wsp
rm -rf $d/private
cp -a $o/private $d/private
for p in lock locks cache run lib; do mkdir -p $d/var/$p; done
find $d $t/alp/usr/lib -type f | while read -r f; do
	readelf -d "$f" 2>/dev/null | grep -q 'R\(UN\)*PATH' || continue
	case $f in
	*/libnss_winbind.so.2) ;;
	*) patchelf --set-rpath /usr/local/samba/lib:/usr/local/samba/lib/private "$f" ;;
	esac
done

mv $d n/samba
rm -rf $t/alp/usr/local
cp -a $t/alp n/ext/
rm -rf $t
tar cf - -C n --sort=name --numeric-owner --owner=0 --group=0 samba |
    bzip2 -9 > n/samba4.tbz
du -sm n/samba
rm -rf n/samba
ls -l n/samba4.tbz
