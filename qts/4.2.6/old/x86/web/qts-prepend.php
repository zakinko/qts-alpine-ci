<?php
/*
 * qts-prepend.php: functions that PHP 5 had and the applications of QTS 4.2.6 still call.
 * Only those that a search of all their scripts found. Each one behaves as the manual of PHP 5 says.
 */

if (!function_exists('ereg')) {
	/* A backslash between brackets stands for itself in POSIX, and has to be doubled for PCRE. */
	function _qts_pcre($pattern, $flags = '')
	{
		$brackets = '/\[\^?\]?(?:\[:[a-z]+:\]|[^\]])*\]|\\\\./s';
		$p = preg_replace_callback($brackets,
		    fn($m) => $m[0][0] === '[' ? str_replace('\\', '\\\\', $m[0]) : $m[0], $pattern);
		return "\x01" . $p . "\x01D" . $flags;
	}

	function _qts_ereg($pattern, $string, &$regs, $argc, $flags)
	{
		$n = preg_match(_qts_pcre($pattern, $flags), $string, $m);
		if (!$n)
			return false;
		if ($argc < 3)
			return 1;
		/* PHP 5 filled ten places at least, with false where nothing matched */
		$regs = array_map(fn($s) => $s === '' ? false : $s, array_pad($m, 10, ''));
		return max(strlen($m[0]), 1);
	}

	function ereg($pattern, $string, &$regs = null)
	{
		return _qts_ereg($pattern, $string, $regs, func_num_args(), '');
	}

	function eregi($pattern, $string, &$regs = null)
	{
		return _qts_ereg($pattern, $string, $regs, func_num_args(), 'i');
	}

	function ereg_replace($pattern, $replacement, $string)
	{
		/* \0 to \9 are references, $1 is not */
		return preg_replace(_qts_pcre($pattern), str_replace('$', '\\$', $replacement), $string);
	}
}

if (!function_exists('get_magic_quotes_gpc')) {
	function get_magic_quotes_gpc() { return false; }
	function get_magic_quotes_runtime() { return false; }
	function set_magic_quotes_runtime($new) { return false; }
}

if (!function_exists('sqlite_escape_string')) {
	/* the scripts give the result to SQLite 3 */
	function sqlite_escape_string($s) { return SQLite3::escapeString((string)$s); }
}
