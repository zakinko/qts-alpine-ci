#!/bin/sh
#
# packages.sh: the packages of Alpine that go into QTS 6.1
#
# For ci/state.sh: the test runs again when one of them changes.

awk '!/^#/ { print $2 }' build/programs
echo samba-server samba-client samba-common-tools samba-winbind
echo linux-pam openssl krb5 stunnel
