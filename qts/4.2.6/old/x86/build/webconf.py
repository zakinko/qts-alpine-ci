#!/usr/bin/python3 -I
# webconf.py INITRD_TREE: the configuration of QTS 4.2.6 for Apache 2.4 and PHP 8. The scripts of QTS
# convert /etc/config/apache themselves, in both directions, so only what comes from the firmware is
# changed here. Every place must match, or the build stops.
import os, re, sys

FASTCGI = '''\
# PHP runs in php-fpm. mod_fastcgi, which QTS used, does not exist for Apache 2.4.
LoadModule proxy_module modules/mod_proxy.so
LoadModule proxy_fcgi_module modules/mod_proxy_fcgi.so
<FilesMatch "\\.(php|php3|php4|php5|phtml)$">
	SetHandler "proxy:unix:/var/run/%s|fcgi://%s"
</FilesMatch>
<Proxy "fcgi://%s">
	ProxySet timeout=600
</Proxy>
'''
EXTENSIONS = '''curl calendar iconv gd session pdo sqlite3 mysqlnd pdo_mysql pdo_sqlite mysqli openssl zip bcmath
	dba exif ftp gettext imap ldap mbstring pcntl shmop soap sockets ctype dom xsl fileinfo phar posix
	simplexml tokenizer xml xmlreader xmlwriter'''.split()


def edit(path, pairs):
    raw = open(path, encoding='latin-1', newline='').read()
    for old, new, count in pairs:
        raw, n = re.subn(old, lambda m: new, raw, flags=re.M)
        if n != count:
            sys.exit(f'{path}: {n} matches for {old!r}, not {count}')
    write(path, raw)


def write(path, text):
    with open(path, 'w', encoding='latin-1', newline='') as f:
        f.write(text)


def main():
    etc = os.path.join(sys.argv[1], 'etc'); conf = os.path.join(etc, 'default_config')
    for f in ('sys-proxy.conf.tplt', 'sys-proxy-ssl.conf.tplt', 'sys-proxy-redirect.conf.tplt', 'dav-sys.conf'):
        edit(os.path.join(conf, 'apache-' + f), [
            (r'^LockFile .*\n', '', 1), (r'^DefaultType text/plain', 'DefaultType none', 1)])
    # _thttpd_ mixes what a CGI prints on its standard error with the headers
    for f in ('sys-proxy.conf.tplt', 'sys-proxy-ssl.conf.tplt'):
        edit(os.path.join(conf, 'apache-' + f), [
            (r'^ProxyPreserveHost On', 'ProxyPreserveHost On\nProxyBadHeader Ignore', 1)])
    for f in ('sys-proxy-ssl.conf.tplt', 'dav-sys-ssl.conf', 'ssl.conf'):
        edit(os.path.join(conf, 'apache-' + f), [(r'^SSLMutex .*\n', '', 1)])
    # Qthttpd.sh turns the Order and Deny of apache.conf into Require, which a Deny for the same / in
    # this file would overrule. Qthttpd.sh copies it to the disks at a start, unless QWEB CustomLog is on.
    edit(os.path.join(conf, 'apache-ssl.conf'), [
        (r'^\tOrder deny,allow\n\tDeny from all\n', '\tRequire all denied\n', 1)])
    write(os.path.join(conf, 'apache-fastcgi.conf'), FASTCGI % ('php-fpm.sock', 'web', 'web'))
    write(os.path.join(conf, 'apache-sys-fastcgi.conf'), FASTCGI % ('php-fpm-sys-proxy.sock', 'sys', 'sys'))
    # It loads mod_fastcgi for a program that the models of 4.2.6 do not have, and is always included.
    write(os.path.join(conf, 'apache-netmgr.conf'), '# netmgr is not in this firmware\n')
    # A process of Apache 2.4 does not read the file that an official firmware left on the disks: the
    # file of the firmware is included, which is also right after going back to the official one.
    edit(os.path.join(conf, 'apache.conf'), [
        (r'/etc/config/apache/extra/apache-fastcgi\.conf', '/etc/default_config/apache-fastcgi.conf', 1)])
    edit(os.path.join(conf, 'apache-alias.conf'), [(r'^Include (?=\S*/\*\.conf)', 'IncludeOptional ', 1)])
    edit(os.path.join(etc, 'init.d/Qthttpd.sh'), [
        # These modules are part of our Apache; the lines are also removed from what is on the disks.
        (r'^\s*/bin/grep "\^LoadModule".*/mod_authn_core\.so".*\n\s*if .*\n(\s*/bin/sed -i \'[4-7] i.*\n){4}\s*fi\n',
         '\t/bin/sed -i -E \'/^LoadModule (authn_core|auth_basic|authz_user|authz_groupfile)_module/d\' '
         '${APACHE_CONF_DIR}/extra/apache-dav.conf\n', 1),
        (r'^prepare_config\(\)\n\{\n', '''prepare_config()
{
	/bin/sed -i 's#^Include .*/apache-fastcgi.conf#Include /etc/default_config/apache-fastcgi.conf#' ${APACHE_CONF}
	# php-fpm of PHP 5 took # for a comment
	/bin/sed -i 's/^#/;/' ${PHPFPM_CONF} 2>/dev/null
	/bin/sed -i -e '/^	Order deny,allow/d' -e 's/^	Deny from all/	Require all denied/' ${APACHE_CONF_DIR}/extra/apache-ssl.conf 2>/dev/null
	/bin/mkdir -p /var/log/php83
''', 1),
        (r'modules/mod_fastcgi\.so', 'modules/mod_proxy_fcgi.so', 1),
        (r'"Include /etc/config/apache/extra/apache-fastcgi\.conf"', '"Include /etc/default_config/apache-fastcgi.conf"', 1)])
    edit(os.path.join(conf, 'php-fpm.conf'), [(r'^#log_level', ';log_level', 1)])
    write(os.path.join(conf, 'php.d/ext.ini'),
          'auto_prepend_file = /usr/local/apache/lib/qts-prepend.php\n'
          + ''.join(f'extension = {e}.so\n' for e in EXTENSIONS))
    # what the programs of Alpine look for by default
    os.makedirs(os.path.join(etc, 'php83'))
    os.symlink('/etc/config/php.ini', os.path.join(etc, 'php83/php.ini'))
    os.symlink('/etc/default_config/php.d', os.path.join(etc, 'php83/conf.d'))
    path = os.path.join(etc, 'ld-musl-i386.path')
    write(path, open(path).read().strip() + ':/usr/local/apache/alp/lib:/usr/local/apache/alp/usr/lib\n')


main()
