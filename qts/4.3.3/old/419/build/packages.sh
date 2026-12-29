#!/bin/sh
# packages.sh
# Build every package that the firmware needs, in the order of their
# dependencies.  The toolchain (setup.sh) comes first.
exec sh "$(dirname "$0")/pk.sh" \
    pkgconf zlib openssl skalibs utmps busybox ncurses readline bash \
    bzip2 attr acl tar coreutils openssh-qts lsof popt gmp nettle libtasn1 \
    libunistring gnutls bsd-compat-headers libtirpc openldap musl-nscd nss-pam-ldapd \
    samba-qts curl wget rsync community/stunnel ethtool \
    expat pcre2 apr apr-util apache-qts sqlite libpng libjpeg-turbo \
    freetype libxml2 libxslt oniguruma libzip php-qts \
    db iniparser libevent libgpg-error libgcrypt community/bstring \
    netatalk-qts zip unzip screen inotify-tools pidof-qts \
    libcap keyutils libdaemon libuuid rpcbind-qts nfs-qts avahi-qts proftpd-qts
