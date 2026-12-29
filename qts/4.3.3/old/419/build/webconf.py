#!/usr/bin/python3 -I
"""webconf.py INITRD: the web configuration of QTS 4.3.3 for PHP 8.3 in php-fpm.

QTS 4.3.3 already has Apache 2.4 and its scripts know php-fpm: they use it when
"apache -V" says worker.  What is left is what named mod_fastcgi, mod_php5 and
the directives of the prefork MPM.
Every place must match, or the build stops.
"""
import os
import re
import sys

FASTCGI = '''\
# PHP runs in php-fpm.  mod_proxy_fcgi is the part of Apache that talks to it.
<IfModule !proxy_module>
	LoadModule proxy_module modules/mod_proxy.so
</IfModule>
<IfModule !proxy_fcgi_module>
	LoadModule proxy_fcgi_module modules/mod_proxy_fcgi.so
</IfModule>
<FilesMatch "\\.(php|php3|php4|php5|phtml)$">
	SetHandler "proxy:unix:/var/run/%(sock)s|fcgi://%(name)s/"
</FilesMatch>
<Proxy "fcgi://%(name)s/">
	ProxySet timeout=600
</Proxy>
'''
# The proxies of the management page and WebDAV have few users: one process with
# 16 threads where there were 5 processes.
WORKER = [
    (r'^MinSpareServers .*$', 'ThreadsPerChild 16\nMinSpareThreads 8', 1),
    (r'^MaxSpareServers .*$', 'MaxSpareThreads 48', 1),
    (r'^StartServers .*$', 'StartServers 1', 1)]
# QTS has no netmgr for this model, and the rest of the file named mod_fastcgi.
NETMGR = '''\
<IfModule alias_module>
    ProxyPass /netmgr !
</IfModule>
'''
SHARED = '''curl calendar iconv gd session pdo sqlite3 mysqlnd pdo_mysql pdo_sqlite
	mysqli openssl zip bcmath dba exif fileinfo ftp ldap mbstring pcntl shmop soap sockets
	xsl'''.split()


def edit(path, pairs):
    """Replace each pattern of pairs, which must match exactly count times."""
    with open(path, encoding='latin-1', newline='') as f:
        text = f.read()
    for pattern, new, count in pairs:
        text, n = re.subn(pattern, lambda _: new, text, flags=re.M)
        if n != count:
            sys.exit(f'{path}: {n} matches for {pattern!r}, not {count}')
    write(path, text)


def write(path, text):
    with open(path, 'w', encoding='latin-1', newline='') as f:
        f.write(text)


def drop_php_flags(conf):
    """php_flag and php_value belong to mod_php5.  php.ini has the same values."""
    for name in sorted(os.listdir(conf)):
        path = os.path.join(conf, name)
        if name.startswith('apache-') and os.path.isfile(path):
            edit_all(path, r'^[ \t]*php_(flag|value)[ \t].*\n')


def edit_all(path, pattern):
    with open(path, encoding='latin-1', newline='') as f:
        text = f.read()
    write(path, re.sub(pattern, '', text, flags=re.M))


def main():
    etc = os.path.join(sys.argv[1], 'etc')
    conf = os.path.join(etc, 'default_config')
    php5 = r'^LoadModule php5_module modules/libphp5\.so[ \t\r]*\n'

    drop_php_flags(conf)
    edit(os.path.join(conf, 'apache.conf'), [(php5, '', 1)])
    for name in ('apache-sys-proxy.conf.tplt', 'apache-sys-proxy-ssl.conf.tplt'):
        edit(os.path.join(conf, name), [
            (php5, '', 1),
            (r'^PHPINIDir .*$', 'Include /etc/default_config/apache-sys-fastcgi.conf', 1)])
    for name in ('apache-sys-proxy.conf.tplt', 'apache-sys-proxy-ssl.conf.tplt',
                 'apache-sys-proxy-redirect.conf.tplt', 'apache-dav-sys.conf'):
        edit(os.path.join(conf, name), WORKER)
    write(os.path.join(conf, 'apache/extra/apache-netmgr.conf'), NETMGR)
    write(os.path.join(conf, 'apache-fastcgi.conf'),
          FASTCGI % {'sock': 'php-fpm.sock', 'name': 'web'})
    write(os.path.join(conf, 'apache-sys-fastcgi.conf'),
          FASTCGI % {'sock': 'php-fpm-sys-proxy.sock', 'name': 'sys'})
    edit(os.path.join(etc, 'init.d/Qthttpd.sh'), [
        (r'modules/mod_fastcgi\.so', 'modules/mod_proxy_fcgi.so', 1)])
    write(os.path.join(conf, 'php.d/ext.ini'),
          'auto_prepend_file = /usr/local/apache/lib/qts-prepend.php\n'
          + ''.join(f'extension = {e}.so\n' for e in SHARED))


main()
