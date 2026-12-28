#!/bin/sh
#
# build.sh: open the official firmware of the TS-439
#
# In Alpine, by ci/alpine.sh.  Takes /w/fw of fetch.sh.  What is made from it
# comes here, and ends in /w/vm for a test.sh.

set -eu
apk add -q python3 tar xz
python3 -I build/unpack.py /w/fw/ts439.zip /w/ts439
sh ci/cksum.sh /w/ts439
