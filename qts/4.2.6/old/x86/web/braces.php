<?php
/* braces.php FILE...: $s{0} to $s[0], which is all that PHP 8 reads */
foreach (array_slice($argv, 1) as $f) {
	$t = token_get_all(file_get_contents($f)); $out = ''; $stack = []; $prev = null; $n = 0;
	$pp = null;
	foreach ($t as $x) {
		$s = is_array($x) ? $x[1] : $x;
		if (is_array($x) && in_array($x[0], [T_WHITESPACE, T_COMMENT])) { $out .= $s; continue; }
		if ($x === '{') {
			$is = is_array($prev) && ($prev[0] == T_VARIABLE || ($prev[0] == T_STRING && is_array($pp) && $pp[0] == T_OBJECT_OPERATOR)) || $prev === ']';
			$stack[] = $is; if ($is) { $s = '['; $n++; }
		} elseif (is_array($x) && in_array($x[0], [T_CURLY_OPEN, T_DOLLAR_OPEN_CURLY_BRACES])) $stack[] = false;
		elseif ($x === '}' && array_pop($stack)) { $s = ']'; $x = ']'; }
		$out .= $s; $pp = $prev; $prev = $x;
	}
	if ($n) file_put_contents($f, $out);
	echo "$f $n\n";
}
