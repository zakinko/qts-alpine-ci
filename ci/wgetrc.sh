#!/bin/sh
#
# wgetrc.sh: a server that is busy is asked again
#
# In the container.  The wget of busybox does not do that.

set -eu
apk add -q wget
printf 'tries = 6\nwaitretry = 20\nretry_on_http_error = 429,500,502,503,504\n' >> /etc/wgetrc
