#!/usr/bin/python3 -I
"""abi.py ELF.tsv MUSL_TREE: could the closed programs run on musl and gcompat?

Counts the names of glibc that nobody has, and those that both have but with
another layout on 32-bit ARM (off_t, ino_t, time_t, struct stat).
"""
import collections, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from inv import elf
have = set()
for l in ("ld-musl-armhf.so.1", "libgcompat.so.0"):
    have |= set(elf(os.path.join(sys.argv[2], "lib", l))[2])
rows = [l.rstrip("\n").split("\t") for l in open(sys.argv[1])]
own = set()
for r in rows:
    if "/lib/ld-2" in r[0] or os.path.basename(r[0]).startswith(("libc-2", "libpthread-2", "libdl-2", "libm-2", "librt-2", "libresolv-2", "libcrypt-2", "libutil-2", "libnsl-2", "ld-")): continue
    own |= set(r[3].split(","))
off32 = """open creat openat lseek pread pwrite ftruncate truncate mmap fopen freopen tmpfile fseeko ftello
sendfile mkstemp posix_fadvise posix_fallocate readdir readdir_r scandir alphasort getdents fcntl lockf
getrlimit setrlimit statfs fstatfs statvfs fstatvfs glob globfree ftw nftw fgetpos fsetpos preadv pwritev
__xstat __lxstat __fxstat __fxstatat fts_open fts_read aio_read aio_write lio_listio""".split()
skip = {"open", "creat", "openat", "fopen", "freopen", "tmpfile", "mkstemp"}   # same but O_LARGEFILE
miss, o32, x64 = (collections.defaultdict(set) for _ in range(3))
for r in rows:
    for u in r[2].split(","):
        n, _, v = u.partition("@")
        if not v.startswith("G"): continue
        weak = v.endswith("?")
        if n not in have and n not in own and not weak: miss[n].add(r[0])
        if n in off32 and n not in skip: o32[n].add(r[0])
        if n in ("__xstat64", "__lxstat64", "__fxstat64", "__fxstatat64"): x64[n].add(r[0])
def show(t, d):
    print("%s: %d names, %d files" % (t, len(d), len(set().union(*d.values())) if d else 0))
    print("  " + " ".join("%s:%d" % (k, len(v)) for k, v in sorted(d.items(), key=lambda p: -len(p[1]))))
show("missing", miss); show("32-bit layout", o32); show("struct stat64 through gcompat", x64)
