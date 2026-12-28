# In the VM: QTS still refuses what is not signed.
#
# The packages of its list pass as they are, and fail with one byte changed or
# without the signature.  samba4.tbz is ours and is not in the list (2).  The
# files on the boot disk are signed by QNAP or with the key of this run.

verify=/etc/init.d/cs_fw_verify.sh
from=/mnt/HDA_ROOT/update_pkg
status=0

# check FILE STATUS WHAT
check()
{
	$verify verify_tgz "$1" > /dev/null 2>&1
	rc=$?
	[ $rc = "$2" ] || { echo "${1##*/} $3: $rc, not $2"; status=1; }
}

# change FILE: another byte in the middle
change()
{
	at=$(($(stat -c %s "$1") / 2))
	for byte in '\377' '\000'; do
		printf "$byte" | dd of="$1" bs=1 seek=$at conv=notrunc 2> /dev/null
		cmp -s "$1" "$from/$1" || break
	done
}

mkdir -p /share/CACHEDEV1_DATA/.citest
cd /share/CACHEDEV1_DATA/.citest || exit 1
n=0
for f in $(sed -n 's/^TGZ_LIST="\(.*\)"$/\1/p' $verify); do
	[ -f "$from/$f" ] || continue
	cp "$from/$f" "$from/$f.sign" .
	check "$PWD/$f" 0 "as it is"
	change "$f"
	check "$PWD/$f" 1 "changed"
	cp "$from/$f" .
	mv "$f.sign" signature
	check "$PWD/$f" 1 "without a signature"
	: > "$f"
	n=$((n + 1))
done
cd /
rm -rf /share/CACHEDEV1_DATA/.citest
echo "$n packages checked"
[ $n -ge 15 ] || status=1
[ -f $from/samba4.tbz ] || { echo "no samba4.tbz"; status=1; }
check $from/samba4.tbz 2 "is in the list"

$verify verify_fw_code_signing > /dev/null 2>&1
log=/tmp/check_fw_code_signing.log
good=$(grep -c '^0:0:' $log)
bad=$(grep -E '^-?[0-9]*:-?[0-9]*:' $log | grep -vc '^0:0:')
echo "boot disk: $good files right, $bad wrong"
[ "$good" -ge 5 ] && [ "$bad" = 0 ] || status=1
exit $status
