#!/bin/sh
# phpfix.sh PHP TREE: the scripts of QTS 4.2.6 in TREE that PHP 8 does not read
#	PHP	the php command of 8.3 (with tokenizer), as the user would type it
# Two files that no PHP reads, AS.php and class_list.php, stay as they are.
set -e
h=$(cd "$(dirname "$0")" && pwd); php=$1 t=$2
one() { n=$(grep -c "$2" "$1" || :); [ "$n" = "$3" ] || { echo "$1: $n of $2" >&2; exit 1; }; }
f=$(find "$t" -name IPTC.php -path '*/exif/*'); if [ -n "$f" ]; then
	one "$f" '^0[89] => ' 2; sed -i 's/^0\([89]\) => /\1 => /' "$f"; fi
f=$(find "$t" -name module.audio-video.asf.php); if [ -n "$f" ]; then
	sed -i '/^\t\t\treturn false;\r*$/{n;/^\t\t\tbreak;\r*$/d}' "$f"; fi
f=$(find "$t" -name push.php -path '*/photostation2/api/*'); if [ -n "$f" ]; then
	one "$f" '^  continue;' 1; sed -i 's/^  continue;/  exit;/' "$f"; fi
find "$t" -name '*.php' -type f | while read -r f; do
	$php -n -l "$f" >/dev/null 2>&1 </dev/null && continue
	$php -n -d extension=tokenizer "$h/../web/braces.php" "$f" </dev/null
	$php -n -l "$f" 2>&1 </dev/null | grep -E '^(Parse|Fatal)' || :
done
