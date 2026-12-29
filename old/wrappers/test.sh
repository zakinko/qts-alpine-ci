#!/bin/sh
# test.sh openssl
# Try the wrappers against a stand-in for busybox that prints its arguments, so
# that nothing here can power the machine off.  The openssl named is version 3.
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d "${TMPDIR:-/var/tmp}/wrap.XXXXXX") || exit 1
trap 'rm -rf "$t"' EXIT
bad=0

# is what want got
is()
{
	if [ "$2" = "$3" ]; then echo "ok   $1"
	else echo "BAD  $1: want [$2] got [$3]"; bad=1; fi
}

printf '%s\n' '#!/bin/sh' 'echo "$*"' > "$t/busybox"
chmod 755 "$t/busybox"
ln -s "$1" "$t/openssl.bin"
sh "$here/install.sh" "$t" "$t" ps mount poweroff dd openssl
ln -s poweroff "$t/reboot"

is 'ps --columns' 'ps ' "$("$t/ps" --columns 256) "
is 'ps --columns alone' 'ps' "$("$t/ps" --columns)"
is 'mount -l' 'mount' "$("$t/mount" -l)"
is 'mount with a space' 'mount /a b' "$("$t/mount" '/a b')"
is 'dd' 'dd if=/a b count=1 iflag=fullblock' "$("$t/dd" 'if=/a b' count=1)"
is 'poweroff' 'poweroff' "$("$t/poweroff")"
is 'poweroff -d +0' 'poweroff' "$("$t/poweroff" -d +0)"
is 'poweroff -d1 -f' 'poweroff -f' "$("$t/poweroff" -d1 -f)"
is 'reboot' 'reboot' "$("$t/reboot")"
is 'poweroff -d x' '' "$("$t/poweroff" -d x 2>/dev/null)"
is 'poweroff -d' '' "$("$t/poweroff" -d 2>/dev/null)"

# the way genpowerfail.sh calls it off
"$t/poweroff" -d +30 > "$t/out" 2>&1 &
sleep 1
kill $(pidof poweroff) 2>/dev/null
wait
is 'called off by name' '' "$(cat "$t/out")"

"$t/openssl" req -x509 -newkey rsa:2048 -nodes -subj /C=TW/O=Test/CN=a \
    -keyout "$t/k" -out "$t/c" 2>/dev/null
is 'issuer' 'O=Test' "$("$t/openssl" x509 -noout -issuer -in "$t/c" |
    awk -F / '{print $3}')"
is 'nameopt of the caller' 'issuer=C=TW,O=Test,CN=a' "$("$t/openssl" x509 \
    -noout -issuer -nameopt RFC2253 -in "$t/c" | sed 's/CN=a,O=Test,C=TW/C=TW,O=Test,CN=a/')"
exit $bad
