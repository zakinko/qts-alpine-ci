#!/bin/sh
#
# state.sh: a name for everything that a test depends on
#
# In Alpine, by ci/alpine.sh, with the list of the firmware in /w/firmware.  It
# changes with our files, the firmware and the packages of Alpine.

set -eu
{
	find . -type f | LC_ALL=C sort | tr '\n' '\0' | xargs -0 sha256sum
	cat /w/firmware
	if [ -f ci/qts/packages.sh ]; then
		apk update -q
		# shellcheck disable=SC2046
		apk add --simulate $(sh ci/qts/packages.sh) > /w/packages
		sed -n 's/.*Installing //p' /w/packages | LC_ALL=C sort
	fi
} > /w/state.in
sha256sum < /w/state.in | cut -c 1-16 > /w/state
