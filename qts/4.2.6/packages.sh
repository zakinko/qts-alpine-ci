#!/bin/sh
#
# packages.sh: the packages of Alpine that go into QTS 4.2.6, for ci/state.sh

for f in mkroot web samba; do
	sh old/x86/build/$f.sh packages
done
