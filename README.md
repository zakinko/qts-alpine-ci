# QTS on Alpine: build and test

Builds QTS with Alpine Linux (musl) in place of its base system, starts it in a
VM and tests it. It is not a QNAP product, and QNAP has nothing to do with it.

No file of QNAP is in this repository, in its caches or in its logs. A run
downloads the official firmware from QNAP, checks its sha256, puts the image
together on the runner and throws it away with the runner. The key that signs
the boot files is made in the run and goes the same way. There are no images to
download here.

## Where things are

What a run needs is put together from these places, and nothing is in two of them:

| Where | What |
|---|---|
| here, outside `qts` | the same for every NAS: musl, gcompat, opening a firmware, the tests of the libraries |
| here, `old` | for QTS before 6, which has old kernels: patches and wrappers that more than one version uses |
| here, `qts/VERSION` | for one version of QTS, on any architecture: which programs are replaced and by what, Samba, OpenSSL, the settings, the build and the test |
| `MODEL` in the repository of its architecture | for one NAS: the version of QTS, the address and sum of the firmware, the files of the board, the virtual machine |

The repositories for the architectures are
[x86_64](https://github.com/zakinko/qnap-x86_64-qts),
[x86](https://github.com/zakinko/qnap-x86-qts),
[armel](https://github.com/zakinko/qnap-armel-qts) and
[armv7](https://github.com/zakinko/qnap-armv7-qts).
`ci/src.sh` lays them over each other. A version without a `build.sh` has its
firmware opened and its sums checked, and the run says that there is no test yet.

## What runs when

| Workflow | When | What |
|---|---|---|
| "libraries" here | a push, once a week | musl and gcompat against the glibc of Debian; no file of QNAP |
| "all" here | a push | the test of every model the change is for: those with that QTS for a change in `qts/VERSION`, those before QTS 6 for one in `old`, all of them otherwise |
| "MODEL" in its repository | a push that changes the model, once a week | the test of the model |

The weekly run takes the newest firmware that QNAP offers with the same major
version, and the packages of Alpine as they are that day. If nothing has changed
since it passed, it stops there and says so.

## Adding a model or a version

	MODEL/qts           the version of QTS: 6.1, 4.2.6
	MODEL/firmware      NAME SHA256 URL ID, one line for each file; ID is the
	                    model_id of the page for downloads of QNAP
	MODEL/model         shell functions and names for the scripts of the version

	qts/VERSION/build.sh      /w/fw and /w/programs in, /w/vm out; in Alpine, as root
	qts/VERSION/test.sh       DIR: starts DIR/vm and tests it; on the runner
	qts/VERSION/programs.sh   what else is built from source, into /w/programs
	qts/VERSION/sources       the files programs.sh depends on
	qts/VERSION/packages.sh   prints the packages of Alpine that go in
	qts/VERSION/DIR           goes over DIR of the common part

The files are copied from another repository; changes made here get lost.

## Licence

BSD, see [LICENSE](LICENSE). The patches for musl, gcompat, Samba, musl-nscd and
ntp are under the licences of these projects.
