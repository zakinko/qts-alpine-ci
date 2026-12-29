#!/bin/sh
# web.sh OFFICIAL ALPINE APACHE HAVE OUT.tgz: apache_php5.tgz of QTS 4.2.6, with Apache 2.4 and PHP 8.3
#	OFFICIAL	apache/ of the official one, for conf, cgi-bin, checkgid and pwauth
#	ALPINE		tree of a86.sh with the packages of "web.sh packages"
#	APACHE		usr/local/apache of the package apache2-qts
#	HAVE		the tree of mkroot.sh: its libraries are not copied again
set -eo pipefail
X="ctype curl calendar iconv gd session pdo sqlite3 mysqlnd pdo_mysql pdo_sqlite mysqli openssl zip bcmath
	dba exif ftp gettext imap ldap mbstring pcntl shmop soap sockets xsl dom fileinfo phar posix simplexml
	tokenizer xml xmlreader xmlwriter opcache"
[ "$1" != packages ] || { echo alpine-baselayout-data apr apr-util pcre2 php83 php83-fpm php83-cgi $(for x in $X; do echo php83-$x; done); exit; }
[ $# = 5 ] || { echo "usage: $0 OFFICIAL ALPINE APACHE HAVE OUT.tgz" >&2; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); q=$1 a=$2 p=$3 have=$4 out=$5
t=$(mktemp -d "$out.XXXXXX"); trap 'rm -rf "$t"' EXIT
d=$t/apache; mkdir -p "$d/lib" "$d/logs"
cp -a "$p/." "$d/"

# the libraries of Apache itself come from the same Alpine
mkdir "$t/root"; cp -a "$a/." "$t/root/"; cp -a "$p/bin/apache" "$t/root/usr/bin/"
for m in "$p"/modules/*.so; do cp "$m" "$t/root/usr/lib/"; done
python3 -I "$h/take.py" "$t/root" "$t/x" usr/bin/apache usr/bin/php83 usr/bin/php-cgi83 usr/sbin/php-fpm83 \
	$(cd "$t/root"; for m in "$p"/modules/*.so; do echo usr/lib/${m##*/}; done) \
	$(for x in $X; do echo usr/lib/php83/modules/$x.so; done)
x=$t/x/alp
mv "$x/usr/bin/php83" "$d/bin/php"; mv "$x/usr/bin/php-cgi83" "$d/bin/php-cgi"; mv "$x/usr/sbin/php-fpm83" "$d/bin/php-fpm"
mv "$x"/usr/lib/php83/modules/*.so "$d/modules/"
for m in "$p"/modules/*.so; do rm "$x/usr/lib/${m##*/}"; done
rm -r "$x/usr/bin" "$x/usr/sbin" "$x/usr/lib/php83"
( cd "$x"; find . ! -type d ) | while read -r f; do
	for r in i r; do if [ -e "$have/$r/alp/$f" ]; then rm -f "$x/$f"; fi; done
done
mv "$x" "$d/alp"
rm -rf "$d/conf"; cp -a "$q/conf" "$q/cgi-bin" "$d/"; cp -a "$q/bin/checkgid" "$q/bin/pwauth" "$d/bin/"
sed -i 's#^Include .*/apache-fastcgi.conf#Include /etc/default_config/apache-fastcgi.conf#' "$d/conf/apache.conf"
rm -f "$d/conf/apache.conf.bak" "$d/conf/extra/apache-fastcgi.conf"
cp "$h/../web/qts-prepend.php" "$d/lib/"
tar cf - -C "$t" --sort=name --numeric-owner --owner=0 --group=0 apache | nice gzip -9n > "$out"
du -sk "$d" "$d"/*; ls -l "$out"
