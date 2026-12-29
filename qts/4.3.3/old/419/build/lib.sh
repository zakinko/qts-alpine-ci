# lib.sh - what mkird.sh and mkext.sh share
# The caller sets AR (the tree that apk made) and t (the tree of QTS).

# link target path...: the paths of QTS become links to a program of Alpine
link()
{
	local to=$1 p
	shift
	for p; do
		[ -e "$t/$p" ] || [ -L "$t/$p" ] ||
		    { echo "not in QTS: $p" >&2; exit 1; }
		rm -f "$t/$p"
		ln -s "$to" "$t/$p"
	done
}

# applets dir name...: the same for applets of busybox
applets()
{
	local dir=$1 n
	shift
	for n; do link /alp/bin/busybox "$dir/$n"; done
}

# The applets that do the same as those of QTS (the list of old/x86).  Not
# here: top, free, df, netstat, ifconfig, route (programs read what they
# print), login, passwd, adduser and the like, crond, crontab, getty, init,
# hwclock, insmod and the like.
usr_applets()
{
	applets usr/bin basename bunzip2 bzcat clear cmp cut dirname env expr \
	    find head hexdump install readlink reset sort stat strings tail \
	    tee test time wc which whoami xargs yes
}

# take path...: programs of Alpine and their libraries go to /alp
take()
{
	python3 -I "$here/../../x86/build/take.py" "$AR" "$t" "$@"
}
