#!/bin/sh
#
# changed.sh FROM TO: the models to test after the commits FROM..TO, as JSON
#
# A change below qts/VERSION is for the models with that version, one of the
# tests for the libraries alone is for none, one below old is for the versions
# before 6, and any other for all of them.
# Without FROM it is all.

set -eu
if [ -z "${1:-}" ] || ! git cat-file -e "$1" 2> /dev/null; then
	versions=all
else
	versions=$(git diff --name-only "$1" "$2" | sed -n '
	    s,^qts/\([^/]*\)/.*,\1,p; t
	    s,^old/.*,old,p; t
	    /^tests\//d; /^ci\/libc\//d; /^README/d; /^LICENSE/d
	    /^models$/d; /libraries\.yml$/d
	    s/.*/all/p' | sort -u | tr '\n' ' ')
fi
awk -v versions="$versions" '
	BEGIN { n = split(versions, v, " "); for (i = 1; i <= n; i++) want[v[i]] = 1 }
	/^#/ || NF < 3 { next }
	want["all"] || want[$3] || (want["old"] && $3 + 0 < 6) {
		list = list (list ? "," : "") \
		    sprintf("{\"model\":\"%s\",\"repository\":\"zakinko/%s\"}", $1, $2)
	}
	END { printf "[%s]\n", list }' models
