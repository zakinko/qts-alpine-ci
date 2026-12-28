# QTS on Alpine: build and test

Builds QTS with Alpine Linux (musl) in place of its base system, starts it in a
VM and tests it. It is not a QNAP product, and QNAP has nothing to do with it.

No file of QNAP is in this repository, in its caches or in its logs. A run
downloads the official firmware from QNAP, checks its sha256, puts the image
together on the runner and throws it away with the runner. The key that signs
the boot files is made in the run and goes the same way. There are no images to
download here.

## Running it

Actions, "test", "Run workflow", and a model:

| Model | What a run does |
|---|---|
| `x53b` | QTS 6 for the TS-x53B: build, first setup, https, SMB, NFS, signatures, second start |
| `ts459` | opens the official firmware |
| `ts439` | opens the official firmware |

"libraries" needs no file of QNAP. It builds musl, gcompat and the other programs,
runs `tests` with them and with the glibc of Debian, and compares the two.

## Files

	build, compat, patches, samba, wrappers    how the image is made
	tests            programs for musl and gcompat
	ci/libc          runs them
	ci/MODEL         for each model:
	    firmware     names, sha256 and addresses of the official files
	    programs.sh  what is built from source; it is kept in a cache
	    sources      the files programs.sh depends on
	    build.sh     makes the image from the firmware and the programs
	    test.sh      starts it and tests it

`programs.sh`, `sources` and `test.sh` may be missing. The scripts `programs.sh` and
`build.sh` run in a container of Alpine, with the directory of the work as `/w`.

The files are copied from another repository; changes made here get lost.

## Licence

BSD, see [LICENSE](LICENSE). The patches for musl, gcompat, Samba, musl-nscd and
ntp are under the licences of these projects.
