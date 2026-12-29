#!/bin/sh
# mkweb.sh official.tgz out.tgz stage
# apache_php5.tgz of QTS 4.3.3 with Apache 2.4 and PHP 8.3 of our packages.
#	official.tgz	the one of the firmware, for conf, cgi-bin, checkgid, pwauth
#	stage		gets alp/, the libraries, which mkext.sh puts on the disk
# checkgid and pwauth are programs of QNAP: they ask libuLinux for a user.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
old=$1 out=$2 stage=$3
AR=/o/419/aroot
A=usr/local/apache

t=$(mktemp -d "$out.XXXXXX")
trap 'rm -rf "$t"' EXIT
tar xzf "$old" -C "$t"
q=$t/apache

python3 -I "$here/../../x86/build/take.py" "$AR" "$t/x" \
    $(cd "$AR"; ls -d $A/bin/* $A/modules/*.so)
d=$t/x/alp/$A
cp -a "$q/conf" "$q/cgi-bin" "$d/"
cp -a "$q/bin/checkgid" "$q/bin/pwauth" "$d/bin/"
mkdir -p "$d/logs" "$d/lib" "$d/links"
cp "$here/../../x86/web/qts-prepend.php" "$d/lib/"

# the scripts of QTS copy these three to bin/ when they are not there
mv "$d/bin/php" "$d/bin/php8.3"
mv "$d/bin/php-fpm" "$d/bin/php-fpm8.3"
for l in "$d/bin" "$d/links"; do
	ln -s php8.3 "$l/php"
	ln -s php-fpm8.3 "$l/php-fpm"
	ln -s php-fpm8.3 "$l/php-fpm-proxy"
done

mkdir "$t/n"
mv "$d" "$t/n/apache"
rm -rf "$t/x/alp/usr/local"
mkdir -p "$stage"
cp -a "$t/x/alp" "$stage/"
tar cf - -C "$t/n" --sort=name --numeric-owner --owner=0 --group=0 apache |
    nice gzip -9n > "$out"
du -sk "$t/n/apache" "$stage"
ls -l "$out"
