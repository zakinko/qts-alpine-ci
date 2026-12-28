#!/bin/sh
#
# extra.sh [DIR]: what finish.sh takes from the two other repositories
#
#	speaker-unmute	releases the speaker mute of the TS-x53B
#	ucode.img	CPU microcode of the Celeron J3355 and J3455
#	patch_verify.sh	accepts an own certificate besides the one of QNAP
#	mkcpio.py	writes the overlay, for the NAS has no cpio that can
#	update_img.sh, ufw_lib.sh, apply.sh	for mkupd.sh: write the other slot

set -eu
dir=${1:-${W:-/w}/extra}
fw=8188bf4				# qnap-unofficial-fw
ucode=73009628d672955e2e1bc62c52005276c158c144	# qnap-cpu-microcode
cpu=06-5c-09
raw=https://raw.githubusercontent.com/zakinko

mkdir -p "$dir"
cd "$dir"
for f in patch_verify.sh mkcpio.py update_img.sh ufw_lib.sh apply.sh; do
	wget -q -O $f $raw/qnap-unofficial-fw/$fw/qpkg/shared/$f
done
wget -q -O speaker-unmute.c $raw/qnap-unofficial-fw/$fw/src/speaker-unmute.c
wget -q -O ucode.sh $raw/qnap-cpu-microcode/$ucode/ucode.sh
wget -q -O list $raw/qnap-cpu-microcode/$ucode/list
sha256sum -c <<X
cb609f6bdc574c7fbe75b590e393f02cf161f5ff8fbe81b8e187cde50bb96f69  patch_verify.sh
df19866336af77ef8c6fd0f76a6cef64db7043adb27e2ef7398caa852a0303fc  mkcpio.py
5079cd319ce5a1ee36c55cd9a655043741765ce91c2e299af797240ed1d334df  update_img.sh
3e324f078633f1d9d170c3a13f86cca54241e252af2e73c3a719aaa90bd29b67  ufw_lib.sh
743eb490bae2d1d647fbbfe15d681e5cbcd729735b21d2d0a5c1a1b5e32a6771  apply.sh
886a6985d9cd45340c1cde5e95d2052fae345847dd81d456d907b0541bffc57d  speaker-unmute.c
c66bf0f95cecfc71a3d8f83930ce40f27179da619ddcf884fac5fde55dd123af  ucode.sh
d69947a8478f81797b70ec4af2031ae472a8e0ede58a9780b2ab89694438f32a  list
X
gcc -O2 -static -Wall -Wextra -Werror -o speaker-unmute speaker-unmute.c
strip speaker-unmute
rm -f ucode.img
sh ucode.sh -c $cpu "$dir/ucode.img"
ls -l speaker-unmute ucode.img
