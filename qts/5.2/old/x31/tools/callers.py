#!/usr/bin/python3 -I
"""callers.py TREE... -- NAME...
How the scripts and the closed programs of QTS call a program: every text with
the name as a command, with its options, and how many files have it."""
import collections
import os
import re
import sys

cut = sys.argv.index("--")
trees, names = sys.argv[1:cut], sys.argv[cut + 1:]
word = "|".join(re.escape(n) for n in names)
# a path in front, or the start of a command
call = re.compile(rb"(?:(?:/usr/local/s?bin|/usr/s?bin|/s?bin)/|(?:^|[|;&`(\"' \t])(?=[a-z0-9_.]+ +-))"
                  rb"(" + word.encode() + rb")((?: +[^|;&`)>\n\"<\x00]{1,60})?)")
seen = {n: collections.defaultdict(set) for n in names}
for tree in trees:
    for d, dirs, files in os.walk(tree):
        dirs[:] = [x for x in dirs if x not in ("dev", "proc", "sys")]
        for f in files:
            p = os.path.join(d, f)
            if os.path.islink(p) or not os.path.isfile(p):
                continue
            with open(p, "rb") as h:
                b = h.read()
            if b[:4] == b"\x7fELF":
                b = b"\n".join(re.findall(rb"[\x09\x20-\x7e]{4,}", b))
            elif b"\0" in b[:4096] or f.endswith((".js", ".css", ".map")):
                continue
            for m in call.finditer(b):
                a = m.group(2).decode("latin-1").split()
                key = " ".join(x for x in a if x.startswith(("-", "+")))[:60]
                seen[m.group(1).decode()][key].add(p)
for n in names:
    print("==", n)
    for k, v in sorted(seen[n].items(), key=lambda x: -len(x[1]))[:14]:
        print("  %4d  %-50s %s" % (len(v), k, os.path.basename(sorted(v)[0])))
