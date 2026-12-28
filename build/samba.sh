#!/bin/sh
#
# samba.sh: /usr/local/samba of the Samba of Alpine, in $W/smb/samba
#
# Run it as root after compat.sh, on the same Alpine.  $W is /w unless it is
# set.  It takes qpk/, alp/ and qb/ of tree.sh, and changes qb/: the links that
# the Samba of Alpine looks for.  samba/install.sh comes after it.
#
# What QNAP has written stays: the scripts, qooba, smb_api_gw and their
# libraries.  They are not linked with Samba.

set -eu
set -o pipefail
W=${W:-/w}
cd "$W"
q=qsmb/samba n=smb/samba t=qb
own="libqooba.so qooba smb_api_gw libconfig_api.so.1.0 libsmb_api.so.1.0"

die()
{
	echo "samba.sh: $*" >&2
	exit 1
}

needed()
{
	readelf -d "$@" 2>/dev/null |
	    sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | sort -u
}

# the programs and libraries that are not of QNAP
elves()
{
	find $n -type f | while read -r f; do
		case " $own " in *" ${f##*/} "*) continue;; esac
		[ "$(head -c 4 "$f" | tail -c 3)" != ELF ] || echo "$f"
	done
}

# copy NAME DIR: a program out of the packages of Samba, when they have it
copy()
{
	for from in bin sbin libexec libexec/samba lib/samba; do
		[ -f "alp/usr/$from/$1" ] || continue
		cp -L "alp/usr/$from/$1" "$2/"
		return
	done
	echo "samba.sh: Alpine has no $1, which QTS has"
}

collect()
{
	rm -rf qsmb smb
	mkdir -p qsmb $n/bin $n/sbin $n/lib $n/libexec
	lzma -dc qpk/samba4.tbz | tar xf - -C qsmb
	[ -f $q/samba4.sh ] || die "no samba4.sh in samba4.tbz"
	apk add -q --root alp --no-cache --no-scripts samba-winbind \
	    samba-winbind-clients samba-client samba-server samba-common-tools \
	    samba-winbind-krb5-locator tdb ldb-tools

	for f in samba4.sh setup_smb.sh qooba libqooba.so private var bind-dns share; do
		cp -a $q/$f $n/
	done
	cp -a alp/usr/lib/samba/. $n/lib/
	cp -a $q/lib/libconfig_api.so* $q/lib/libsmb_api.so* $q/lib/acl_xattr.so $n/lib/
	cp -a $q/bin/smb_api_gw $n/bin/
	cp -a $q/sbin/log_ratelimit.sh $n/sbin/
	ln -s /bin/tar $n/bin/tar
	for d in bin sbin; do
		for f in $q/$d/*; do
			f=${f##*/}
			[ -e $n/$d/$f ] || [ -L $n/$d/$f ] || copy "$f" $n/$d
		done
	done
}

# Next to Samba go only the libraries that /lib/alpine does not have.
libraries()
{
	more=x
	while [ -n "$more" ]; do
		more=
		for l in $(needed $(elves)); do
			case $l in libc.musl*) continue;; esac
			[ ! -e "$n/lib/$l" ] && [ ! -e "$t/lib/alpine/lib/$l" ] || continue
			f=$(find alp/lib alp/usr/lib -name "$l" | head -n 1)
			[ -n "$f" ] || die "no $l"
			cp -L "$f" "$n/lib/$l"
			more=x
		done
	done
	for f in $(elves); do
		strip "$f"
		patchelf --set-rpath /usr/local/samba/lib:/lib/alpine/lib "$f"
	done
}

# one libcrypto, libssl and libstdc++ for all
share()
{
	for l in libcrypto.so.3 libssl.so.3 libstdc++.so.6 libgcc_s.so.1; do
		for d in usr/lib lib; do
			[ -f $t/$d/$l ] && [ ! -L $t/$d/$l ] &&
			    [ -e $t/lib/alpine/lib/$l ] || continue
			ln -sfn /lib/alpine/lib/$l $t/$d/$l
		done
	done
}

# where the Samba of Alpine looks for its files
links()
{
	rm -rf $t/usr/lib/samba
	mkdir -p $t/etc/samba $t/var/lib $t/var/cache $t/var/run
	ln -s /usr/local/samba/lib $t/usr/lib/samba
	ln -sfn /etc/config/smb.conf $t/etc/samba/smb.conf
	ln -sfn /usr/local/samba/var/locks $t/var/lib/samba
	ln -sfn /usr/local/samba/var/lock $t/var/cache/samba
	ln -sfn /usr/local/samba/var/run $t/var/run/samba
	[ -e $t/run ] || [ -L $t/run ] || ln -s var/run $t/run
}

# edit FILE COMMAND: sed has to change something
edit()
{
	cp "$1" edit.old
	sed -i "$2" "$1"
	! cmp -s "$1" edit.old || die "$1 has changed, look at: $2"
	rm -f edit.old
}

settings()
{
	# qnap_macea is not in Alpine, and samba4.sh asks for it before it takes
	# fruit and streams_depot
	edit $n/samba4.sh '/qnap_macea.so \] &&$/d'
	edit $n/samba4.sh 's/ fruit qnap_macea streams_depot"/ fruit streams_depot"/'
	edit $n/samba4.sh 's|^\tVFS_MODULE_PATH=${SMB_PATH}/samba/lib/vfs$|\t# the samba of Alpine has another default\n\t[ -n "`/sbin/getcfg global "private dir" -f ${CONFIG}`" ] \|\| /sbin/setcfg global "private dir" /usr/local/samba/private -f ${CONFIG}\n&|'
	bash -n $n/samba4.sh

	d=/usr/local/samba
	edit $t/etc/default_config/smb.conf "s,^\[global\],[global]\nprivate dir = $d/private\nstate directory = $d/var/locks\nlock directory = $d/var/lock\ncache directory = $d/var/lock\npid directory = $d/var/run\nncalrpc dir = $d/var/run/ncalrpc\nwinbindd socket directory = $d/var/run/winbindd,"
}

[ -d $t/lib/alpine/lib ] && [ -d alp/usr ] || die "run tree.sh first"
collect
libraries
share
links
settings
unshare -m sh -c "mount --bind $n $t/usr/local/samba &&
    for p in sbin/smbd sbin/nmbd sbin/winbindd bin/net bin/pdbedit; do
	chroot $t /usr/local/samba/\$p -V || exit 1
    done"
