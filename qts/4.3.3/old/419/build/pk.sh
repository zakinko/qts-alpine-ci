#!/bin/sh
# pk.sh [-g] pkg...
# Cross build aports for armel in the build chroot, one log for each, and go
# on after a failure.  -g takes the lock that all GCC builds in this VM share.
cd /o/419 || exit 1
mkdir -p log
lock=
if [ "$1" = -g ]; then lock=./lk; shift; fi
for p; do
	n=${p##*/}
	$lock ./ch su b -c "J=${J:-3} boot-armel fortify-headers linux-headers $p" \
	    </dev/null >"log/$n" 2>&1 && ! grep -q '^rc=[1-9]' "log/$n" &&
	    echo "ok $p $(date +%T)" || echo "FAILED $p $(date +%T)"
done >>log/summary
