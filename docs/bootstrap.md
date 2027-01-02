# Bootstrap

nova-pkgs builds a C and C++ toolchain for Windows, and a stdenv on it, on
Windows itself, from the 1,623-byte seed of [stage0-pe32]. The build is a
ladder: each rung is an ordinary derivation, with its recipe in [`pkgs`],
that [nova-nix] builds with the seed or with programs earlier rungs built.
How nova-nix itself runs on Windows is in [its Windows page][nn-windows].

## What is trusted

The goal is a stdenv that builds unmodified nixpkgs, with no prebuilt
toolchain, no Cygwin or MSYS2 runtime, and no WSL or Wine. Two things stay
trusted:

- Windows itself: its kernel and its own DLLs, which the rungs import, such as
  `ntdll.dll`, `kernel32.dll`, `msvcrt.dll`, `ucrtbase.dll`, `user32.dll` and
  `advapi32.dll`.
- The nova-nix executable, which evaluates the recipes, starts every builder,
  and runs two builders itself: `builtin:fetchurl`, which downloads a source,
  and `builtin:unpack`, which unpacks the first archives.

Beyond these two, a build in the stdenv's closure runs no program the ladder did
not build but the seed. The Rust toolchain is outside that closure: `rustc` and
`cargo` are upstream's prebuilt binaries ([Rust](#rust)). So is the package
`nova-nix`, which holds the programs of nova-nix's own release.

### The derivation graph

The derivation graph carries that claim. In the stdenv's closure:

- Every builder is the output of an earlier rung, except hex0's, which is the
  seed, and the two builtins.
- Every leaf is a fixed-output fetch, of the seed or of a source. A source is an
  archive or a single file, such as MinGW-w64's `dirent.c`, the MinGW-w64
  runtime sources busybox-w32 compiles and nixpkgs' `setup.sh`.
- The other inputs are files from this repository, such as the stdenvs' scripts
  and setup hooks and the patches, and scripts evaluation writes.

The graph tests ([`tests/graph`][graph-tests], run by
[`tests/run.sh`][run-tests]) pin this stage by stage:

- [`stage0-pe32.nix`][graph-stage0] checks that the chain's leaves are the seed
  and the five source archives it builds from. It also checks that each step's
  builder is one of its inputs, the program its command runs.
- Each later rung except dllpath has a test of which leaves it adds and which
  input sources it reads.
- [`seed-stdenv.nix`][graph-seed-stdenv] checks that the leaves of Hello's
  closure on the seed stdenv are the seed and the ladder's sources, all fetched
  fixed-output.

### The trust report

`nova-nix trust` reads the same graph and reports what a closure relies on:

- its fixed-output inputs, which of them a build runs as its builder and which
  hold prebuilt code
- the builders that come from outside the closure

The [command-line reference][cli] says what the report holds, and
[`src/Nix/Trust.hs`][trust] how it is made.

A fixed-output input that a builtin fetches or the closure builds is held to the
hash its recipe states. One downloaded from a binary cache is held to the
NarHash the cache's narinfo declares, and to a content address only when the
narinfo states one ([substitution][nn-substitution]).

### Prebuilt files in the sources

Source archives hold prebuilt files no build uses. GNU's GCC and binutils
releases carry zlib's MASM objects, test-suite inputs and Go test data.
stage0-pe32's archive holds `x86/Development/hex0_32-original.exe`, a 2,048-byte
PE that is not the seed, besides a copy of the seed itself.

[`ci/unused-prebuilt.json`][unused] lists each such file with why no build uses
it, and every build that unpacks its archive removes it. The stdenvs' unpack
phase removes the files its `unusedPrebuilt` names, and `builtin:unpack` leaves
out those its derivation's `omit` names in stage0-pe32's trees. The report still
finds them, since it scans the fetched archives.

The Stdenv stage's CI job runs `nova-nix trust --json` on the packages in
[`ci/source-built.nix`][source-built], whose closures hold the whole ladder:
every package but `nova-nix` and `cargo-auditable`, which upstream's `cargo`
builds. It checks the report with [`prebuilt-code.sh`][prebuilt-code], which
lists each rule and fails unless:

- the inputs a build runs as its builder are the seed and hex0, which has the
  seed's hash
- every prebuilt file the report finds is a copy of the seed or a file the list
  names, so stage0-pe32's copy of the seed passes as the seed and the original
  hex0 as a listed file

Windows' own DLLs are no derivation's output, so the report cannot see them.
That no rung starts a program from outside the store is checked as the builds
run ([The process audit](#the-process-audit)).

## The rungs

![The seed ladder's eleven stages in rungs.nix, from the 1,623-byte seed
through stage0, GNU Mes, TinyCC, GCC 4.6.4, 10 and 16 and the x86_64 cross
and native toolchains to bash and the stdenv that runs with it, with an arrow
from what builds each rung to the rung](bootstrap-ladder.svg)

The ladder follows nixpkgs' minimal bootstrap rung for rung where it has
one. Its stages are the eleven lists of [`ci/rungs.nix`][rungs], one CI job
each:

1. **Mes.** [stage0-pe32][stage0]: the seed assembles hex0 ([The seed and
   hex0](#the-seed-and-hex0)), then come hex1, hex2, catm, M0, cc_x86,
   M2-Planet, M1, hex2 again written in C, and kaem. Each is one command of
   stage0-pe32's `x86/mescc-tools-mini.cmd`, in its order, built by the steps
   before it. Those build mescc-tools-extra's programs (`ungz`, `untar`, `cp`,
   `chmod` and the rest). They are 32-bit programs that reach Windows through
   ntdll.

   Then [GNU Mes][mes] 0.28. The stage0 tools build `mes-m2` from Mes's own kaem
   script. MesCC, Mes's C compiler in Scheme, runs on mes-m2 and compiles the
   Mes C library and `mes.exe`.
2. **TinyCC.** janneke's bootstrappable TinyCC, compiled by MesCC on mes,
   writing PE from that first round. Each round's `tcc` then compiles the next
   (boot0 to boot3, then bootstrappable), the rounds handing tcc more of C
   ([`tinycc`][tinycc]). Then upstream TinyCC's source, compiled by the last of
   those rounds and then by itself ([`tinycc-mes`][tinycc-mes]).

   [`tinycc-native`][tinycc-native] is that source as a native Windows compiler
   linking `msvcrt.dll` and `kernel32.dll`. It is compiled twice, so that the
   second build is the compiler compiling itself. Every program it links carries
   a base relocation table, so Windows can load it at any base. It compiles GNU
   make 4.4.1 and busybox-w32, and the three make the seed stdenv.
3. **GCC 4.6.4.** binutils 2.41 and GCC 4.6.4's C compiler (`gcc-core`), built
   by tinycc-native in the seed stdenv, with MinGW-w64 8.0.3's headers and its
   `dirent` functions. That compiler builds MinGW-w64 8.0.3's runtime. `gcc46`
   is the compiler and the runtime laid out in one prefix.
4. **GCC 4.6.4 C++**, built by gcc46.
5. **GCC 10.** GCC 10.4.0 with C and C++, built by GCC 4.6.4's C++ compiler,
   then MinGW-w64 14.0.0's headers, and its runtime compiled by GCC 10.
6. **GCC 16.** GCC 16.2.0 with C and C++, built by GCC 10 against MinGW-w64
   14.0.0.
7. **x86_64.** Everything so far runs as i686 and writes i686. GCC 16 builds
   binutils 2.46 for `x86_64-w64-mingw32` and GCC 16's C compiler for it, both
   running on i686. That compiler compiles MinGW-w64 14.0.0's runtime for
   x86_64.
8. **GCC 16 x86_64.** GCC 16.2.0 with C and C++ for x86_64, built by GCC 16,
   still running on i686. This completes the cross toolchain.
9. **Native x86_64.** binutils 2.46 and GCC 16.2.0 that run on x86_64 and
   write x86_64, built by the cross toolchain. The programs GCC's own build runs
   on the build machine are compiled by GCC 16.
10. **Bash.** The bootstrap stdenv's compiler and linker wrappers over that
    toolchain, with the seed stdenv's shell, applets and make
    ([`pkgs/stdenv/windows/bootstrap`][bootstrap-nix]). With them are built:
    - GNU make, to run each recipe through bash
    - [dllpath][dllpath-repo], which the stdenv's fixup runs
      ([Import paths](#import-paths))
    - GNU Bash 5.3 ([Bash](#bash))
11. **Stdenv.** `makeBinaryWrapper`, the stdenv's wrappers it makes, and the
    stdenv derivation that bash sources ([`pkgs/stdenv/windows`][stdenv]).

Each stage's job also builds checks that run what it built (a `--version`, C and
C++ programs linked and run, GNU Hello on the seed stdenv and on the stdenv). It
compares their output with strings in [`ladder.yml`][ladder] or with answer
files in [`tests/ladder`][test-data].

## The stdenvs

The ladder has three stdenvs with one `mkDerivation` interface, each made
only of tools built from the seed:

- `stdenv` ([`pkgs/stdenv/windows`][stdenv]) is nixpkgs' generic stdenv. Bash is
  every package's builder, and sources a `setup` file that holds nixpkgs'
  `setup.sh`, fetched at a pinned revision and unchanged. So a package's phases
  and the hooks `setup.sh` runs are nixpkgs', but for
  [the Windows differences](#the-windows-differences).

  Its tools are the seed stdenv's applets, `gnumake-native` ([Bash](#bash) says
  why), and a compiler and linker behind wrappers. The wrappers give every build
  the flags the bootstrap stdenv's do, but are programs and not scripts, made by
  [`makeBinaryWrapper`][make-binary-wrapper], so cmake
  and ninja can start them. binutils' other programs, such as `ar` and `ranlib`,
  are on PATH beside them. It builds for
  `x86_64-windows`, and the packages of the set, GNU Hello among them, build
  with it.

  Bash and the applets open long paths, a directory's of 248 characters or more
  and a file's of 260 or more, where Windows' `LongPathsEnabled` setting is on.
  With it off, a source with such a path fails to unpack. Three limits hold with
  it on:

  - An applet that lists a directory fails where the path it is given is longer
    than 257 characters. `cp -r`, which unpacks a source directory, does not
    name the path.
  - make finds no file at a long path.
  - No program starts in a directory whose path has 259 characters or more. `cd`
    enters it, and each program after that fails with `Invalid argument`.

  A package that finds its dependencies with pkg-config takes `pkg-config`
  ([`pkgs/by-name/pk/pkg-config`][pkg-config]) in `nativeBuildInputs`, whose setup
  hook puts the `.pc` files of each dependency on `PKG_CONFIG_PATH`, separated
  by `;`. A `.pc` file that requires another package's, in `Requires.private`
  too, needs that package among the propagated inputs of its own. Nothing sets
  `PKG_CONFIG_SYSROOT_DIR`: a store path is absolute, and pkgconf would put the
  directory in front of its drive.
- `bootstrapStdenv` ([`pkgs/stdenv/windows/bootstrap`][bootstrap-nix]) is the
  seed stdenv's shell and tools with the ladder's native x86_64 GCC and
  binutils behind compiler and linker wrappers. It builds `gnumake-native`,
  dllpath and bash, as `x86_64-windows` derivations.
- `seedStdenv` ([`pkgs/stdenv/windows/seed`][seed-stdenv]) is busybox-w32's
  `sh` and applets, GNU make and TinyCC. It builds binutils, MinGW-w64's
  headers and runtimes, and the GCC rungs but gcc46, as `i686-windows`
  derivations.

### The Windows differences

On Windows `stdenv` adds a preHook, and setup hooks in
[`setup-hooks`][setup-hooks], each with a header that says why. The preHook
respells the variables that hold paths with forward slashes. The hooks:

- unpack a source directory or an archive with busybox's `cp` and `tar`, and
  remove the prebuilt files no build uses
- run `configure` through bash with `--build`
- give the compiler and the linker each dependency's include and lib directories
- write the store path of each DLL an output imports into the file that imports
  it ([Import paths](#import-paths))
- copy the source's [license files](#license-files) into the output

Two of nixpkgs' default hooks are left out because busybox-w32 lacks a command
they run:

- `multiple-outputs.sh` (`readlink -m`), so a package has one output
- `patch-shebangs.sh` (`stat --printf`), so `patchShebangs` is not defined

`__structuredAttrs` is refused.

### License files

The three stdenvs copy the license files of the source's top directory (COPYING,
LICENSE, NOTICE and the like) into the output's `share/licenses/<pname>`. For a
package that builds in a subdirectory, `licenseDirectory` names the one they are
taken from. A package that sets no `pname` has them in `share/licenses/<name>`.

The seed and bootstrap stdenvs copy them at the end of the install phase. The
rungs built without a stdenv, from stage0-pe32 to TinyCC, GNU make, busybox-w32,
gcc46 and mingw-w64-dirent, carry none.

A package whose source bundles code with license texts of its own outside the top
directory copies those beside them in its `postInstall`, as lz4's does.

## The seed and hex0

The seed is `hex0-seed.exe`, 1,623 bytes of 32-bit PE: a program that reads
a file of hexadecimal digit pairs, with comments, and writes the bytes they
spell. It imports nothing: it finds ntdll through the process environment
block and looks up the routines it calls in ntdll's export table.
stage0-pe32 also holds its source, `x86/hex0_x86.hex0`, the same bytes
written as commented hex. [The seed's page][seed-page] on novavero.ai shows
what each byte is for. The seed enters the store as a fetch pinned by its own
hash ([`stage0-pe32/sources.nix`][stage0-sources]):

```nix
seed = fetchurl {
  name = "hex0-seed.exe";
  url = "https://raw.githubusercontent.com/Novavero-AI/stage0-pe32/${stage0-pe32Rev}/bootstrap-seeds/PE32/i386/hex0-seed.exe";
  sha256 = "b9db7be0fed7770be9fca46b7aa551b611fc60eaf1112a053531aae14aa46742";
};
```

hex0 is the first step ([`stage0-pe32/package.nix`][stage0]):

```nix
hex0 =
  stepWith
    {
      outputHashMode = "flat";
      inherit (seed) outputHashAlgo outputHash;
    }
    "hex0.exe"
    seed
    [
      "${x86}/hex0_x86.hex0"
      out
    ];
```

`stepWith` makes a plain `derivation` with that name, `system = "i686-windows"`
and `__noChroot = true`, the program as `builder` and the list as `args`, with
the attributes given added. So for hex0:

- The builder is the seed's store path.
- The first argument is the source inside stage0-pe32's unpacked tree.
- `out` is `builtins.placeholder "out"`, which nova-nix replaces with the
  output's path when it starts the builder.
- The output is fixed, flat, to the seed's own SHA-256.

### Outside the sandbox

No stage0 program has a base relocation table, so none loads anywhere but at its
preferred base. A sandbox that relocates every image, as an AppContainer does,
cannot run one. So every derivation a stage0 program builds, each of kaem's
scripts included, sets `__noChroot`, which asks to build outside the sandbox:

- Under `sandbox = relaxed`, upstream Nix grants that.
- Under `sandbox = true` it is refused, as upstream refuses it. A machine with
  that setting substitutes the derivation, or fails where no substitute exists.
- Where the sandbox is off, the attribute changes nothing but the store paths.

### Building hex0

`nova-nix build . -A stage0-pe32.hex0` realises it:

1. The seed's fetch runs, and its bytes are checked against the hash.
2. stage0-pe32's archive is fetched, and unpacked by `builtin:unpack`.
3. nova-nix starts the seed in a fresh build directory, with `/nix/store/` in
   its builder and arguments respelled as the store's directory ([path
   spellings][nn-path-spellings]). On x64 the seed runs through WoW64, since the
   derivation is `i686-windows`.
4. The seed reads the source and writes `$out`.
5. nova-nix hashes what it wrote and registers it only if the hash is the
   seed's.

So a seed that does not write exactly its own bytes from its own source fails
here, before any later rung runs it. Whether the source spells those bytes can
be checked by hand or with any other hex decoder.

CI's Stage0 jobs also compare each of the ten stage0 programs, hex0 to kaem,
with the SHA-256 stage0-pe32's own CI prints for the same commit, where
`cmd.exe` runs the `.cmd` ([`stage0-windows.sh`][stage0-check]).

## How a rung is written

A rung is a `derivation` call, or a function that makes one. It is in a
`package.nix` under [`pkgs/ladder`][pkgs-ladder], except the four a project may
use as well: bash, dllpath, `gnumake-native` and `makeBinaryWrapper` are under
[`pkgs/by-name`][by-name]. The seed stdenv's applets and the stdenvs' wrappers
are instead in [`seed/default.nix`][seed-stdenv],
[`bootstrap/default.nix`][bootstrap-nix] and [`default.nix`][stdenv-nix] of the
stdenvs.

A rung's inputs are earlier rungs' outputs, named by interpolating them into its
attributes. A store path in a string carries its derivation as context, so the
`.drv` lists that derivation as an input and nova-nix builds it first. What
changes as the ladder climbs is the builder, since each rung builds with
programs earlier rungs made:

| Rungs | Builder | What it runs |
| --- | --- | --- |
| stage0's steps, hex0 to kaem, and mescc-tools-extra's programs | the program the step's command runs | the step's files, as arguments |
| stage0's bin directories, then Mes, TinyCC, GNU make, busybox-w32 and MinGW-w64's `dirent` | kaem | a script that runs earlier rungs' programs by their store paths |
| binutils, MinGW-w64's headers and runtimes, the GCC rungs but gcc46, `gnumake-native`, dllpath and bash | busybox-w32's `busybox.exe sh` | the seed stdenv's `setup.sh`: unpack, patch, configure, build and install |
| the seed stdenv's applets, gcc46 and the bootstrap stdenv's wrappers | busybox-w32's `busybox.exe sh` | a script of their own |
| `makeBinaryWrapper`, the stdenv's tools, wrappers and `setup` | bash | a script of their own |
| the stdenv's packages | bash | nixpkgs' `setup.sh`, sourced from the stdenv's `setup`: nixpkgs' phases |

Nothing else starts a build. No `cmd.exe` runs, and until busybox-w32
exists, no shell but kaem.

### A rung kaem builds

Most kaem rungs are a `kaem.runCommand`, which makes a derivation whose
builder is `kaem.exe`, whose script is written by `writeText`, and whose
`PATH` holds kaem's, mescc-tools' and mescc-tools-extra's directories. A
TinyCC round shows the shape ([`tinycc/common.nix`][tinycc-common]):

```nix
compiler = kaem.runCommand "${pname}-${version}" prev.env ''
  catm config.h
  mkdir -p ''${out}/bin
  ${prev.compiler}/bin/tcc.exe \
    -B ${prev.libs}/lib \
    ...
    ${prev.libs}/lib/crt1.o \
    ${src}/tcc.c \
    -lc \
    -ltcc1
  chmod 555 ''${out}/bin/tcc.exe
'';
```

`prev` is the round before: its `tcc.exe` compiles this round's tcc and links
it against the libraries `prev` compiled. `prev.compiler`, `prev.libs` and
`src` are store paths in the script, so the rung depends on them through it.

### A rung a stdenv builds

binutils, MinGW-w64's headers and runtimes, and the GCC rungs but gcc46 call the
seed stdenv's `mkDerivation` ([`seed/default.nix`][seed-stdenv]). It gives every
package the same builder and tools:

- busybox-w32's `sh` runs `setup.sh`.
- The `initialPath` holds the applets, GNU make and tinycc-native's compiler.
- `CC` is tinycc-native, which compiles binutils and GCC 4.6.4. A later GCC rung
  names the GCC before it in its inputs and configures with it.

The bootstrap stdenv's `mkDerivation` is that one with the native x86_64
toolchain.

## Sources

Every source the ladder reads is a fixed-output derivation, so its store path
follows from its hash and name before anything is downloaded. A fetch must
produce the hash its recipe states.

Each is fetched through [`pkgs/build-support/fetchurl/default.nix`][fetchurl].
Its interface is the bundled `<nix/fetchurl.nix>`'s plus nixpkgs' two
extensions, an ordered `urls` list and `mirror://` URLs. It expands those at
evaluation, since `builtin:fetchurl` runs no shell. It hands a plain single URL
to the bundled `<nix/fetchurl.nix>`, so that derivation is upstream's. Either
way the builder is `builtin:fetchurl`, and the output is hashed flat with
SHA-256.

Each package lists its fetches in `srcs`, and [`ci/sources.nix`][sources]
collects them. [`tests/graph/sources.nix`][graph-sources] checks that the list
holds every fetch in the closure of the set's derivations and no other, each
fixed-output.

A package outside the ladder that wants the tree an archive unpacks to, not the
archive, fetches it with [`fetchzip`][fetchzip], nixpkgs' interface on
`builtin:fetchzip`. nova-nix downloads the archive, unpacks it, strips the root
and fixes the tree by a recursive hash. The cases where the tree can differ from
nixpkgs' are listed in the Haddock of `Nix.Builder.Fetchzip`.

### Unpacking

Nothing in the store can unpack an archive before the ladder has built a tool
that can, and the system's `tar.exe` is not pinned. So the five archives
stage0-pe32's chain reads (stage0-pe32 and the four repositories it builds
from) are unpacked by `builtin:unpack`, inside nova-nix
([`src/Nix/Builder/Unpack.hs`][unpack]). From Mes on, each rung unpacks its
own sources with tools the rungs below it built: mescc-tools-extra's `ungz`
and `untar` in kaem scripts, then busybox's `tar` in the stdenvs' unpack
phase.

### Changes for Windows

A source's changes for Windows live in one of two places:

- A source built from git comes from a fork that carries them as commits. These
  are stage0-pe32, the M2-Planet, M2libc and mescc-tools it builds, and GNU Mes,
  each under Novavero-AI. mescc-tools-extra is upstream's, unchanged.
- A release archive, such as GNU's binutils, GCC and make, MinGW-w64's or
  busybox-w32's, is fetched as released. Its edits stay in its package: patch
  files beside the `package.nix`, compatibility headers, and a script's edits.

TinyCC's two sources, janneke's fork and an upstream commit, are archives too,
edited by `replace` commands in their kaem scripts.

A release archive carries generated files its git tree lacks, such as
`configure` scripts. The ladder could not regenerate them without Autoconf, Perl
and M4, none of which it builds.

## The GNU target

The stdenv builds for the system `x86_64-windows` and the GNU triple
`x86_64-w64-mingw32`.

`x86_64-windows` is the system nova-nix reports on x64 Windows
(`builtins.currentSystem`), and on ARM64 Windows too, where the same x64
executable runs under emulation. It is the system upstream Nix gives itself when
built for Windows, and the double nixpkgs makes of a `*-w64-mingw32` triple.

Every rung before the Bash stage is an `i686-windows` derivation, the native
x86_64 toolchain included, since the seed stdenv's 32-bit tools build it. x64
Windows runs those through WoW64. `gnumake-native`, dllpath, bash, the stdenvs'
wrappers, and what the stdenv builds, are `x86_64-windows`.

`x86_64-w64-mingw32` is MinGW-w64's own triple, the one its build guide
configures binutils and GCC for, and the one nixpkgs'
`mingw-ucrt-x86_64` platform uses. GCC's configuration selects MinGW-w64's
features by the `w64` vendor, and takes a `mingw32` target with any other
vendor for the older mingw.org runtime.

The i686 rungs target `i686-w64-mingw32` the same way, with `i686-pc-mingw32`,
what `config.guess` answers for an i686 MinGW host, as the machine they build
on.

### MinGW-w64

MinGW-w64 provides what GCC needs to write Windows programs: the C library's
and the Windows API's headers, startup objects, and import libraries for
Windows' own DLLs. A program it links imports those DLLs directly,
`kernel32.dll` and its C library's among them.

Windows has two C libraries, and MinGW-w64 is configured for one of them:

- The i686 rungs, from tinycc-native to GCC 16, link `msvcrt.dll`. So do
  `gcc-core-x86_64` and `gcc-x86_64`, which are i686 programs that write x86_64
  ones.
- Every x86_64 program links the UCRT, `ucrtbase.dll`, which is part of Windows
  10 and later: `binutils-native-x86_64`, `gcc-native-x86_64`, the Bash stage
  and all that the stdenv builds. The UCRT has C99's functions, and
  `msvcrt.dll` stops at C89's.

A program imports the UCRT by the names of its API sets, such as
`api-ms-win-crt-runtime-l1-1-0.dll`, which Windows resolves to `ucrtbase.dll`.

Nothing the set builds links both, since each has its own heap, `FILE` and
`errno`. The fixup fails a package whose program or DLL the stdenv linked to
`msvcrt.dll`. `rustc` and `cargo` are upstream's prebuilt programs and run on
`msvcrt.dll`, and the Rust programs they link are the UCRT's. A procedural macro
is a DLL that `rustc` loads, so its process has both libraries. The macro and
`rustc` pass each other nothing that belongs to either.

The ladder builds MinGW-w64 from source, in two versions. v8.0.3 is the newest
whose runtime GCC 4.6.4 can compile. GCC 10 compiles v14.0.0's i686 runtime, and
the x86_64 stage's GCC 16 C compiler its x86_64 runtime. MinGW-w64's headers
configure and install with no compiler.

No program links a Cygwin or MSYS2 runtime, `cygwin1.dll` or MSYS2's fork of it,
`msys-2.0.dll`. It would put a POSIX emulation layer under every program, and
one built from source on the ladder would still be that layer.

### GCC

GCC is the compiler because it can be bootstrapped from the seed. TinyCC
compiles GCC 4.6.4, which is written in C, and GCC 4.6.4 compiles its own C++
compiler. GCC is written in C++ from 4.8 on. GCC 10 is the last series a C++98
compiler builds, and of it 10.4.0, since 10.5.0 fails to build with GCC 4.6
([`gcc10`][gcc10]). GCC 16 needs C++14, which GCC 10 has.

## Reproducibility

A rung's output is meant to depend on its derivation alone, not on the
machine, the user or the time. Each such dependence is removed at its source:

- A build runs in `C:\nix\store\.nova-nix\builds\<hash>`, named by the hash of
  the derivation's first output ([`src/Nix/Builder/BuildDir.hs`][builddir]).
  `TMPDIR`, `TEMPDIR`, `TMP` and `TEMP` point there
  ([`src/Nix/Builder.hs`][builder]), so a path a build records is the same
  wherever it runs.
- tcc's debugging information names the directory tcc ran in and each file by
  the path it opened, a header from the store by the store's physical path. So
  tcc compiles with no `-g`. CI checks that no TinyCC round's `tcc.exe`, and no
  GNU Hello, names the store or its build directory
  ([`no-build-path.sh`][no-build-path]).
- ld stamps a PE image with the time unless told not to, so the GCC rungs and
  the stdenv link with `--no-insert-timestamp`. binutils-native-x86_64's ld
  carries [`implib-timestamp.patch`][implib-patch], with which the flag holds for
  a DLL's import library too. CI checks the stamp in the
  compilers and binutils of the stages from GCC 4.6.4 C++ to Native x86_64, and
  in programs the stdenv's compilers link. tcc writes none.
- The GMP in GCC 4.6.4's tree writes a table of digits per bit at build time
  with the build machine's `log` and `printf`. The last digit differs under the
  ARM64 emulator's x87 arithmetic, so the two GCC 4.6.4 rungs patch GMP to write
  the table from fixed digits ([`gmp-bases-digits.patch`][gmp-patch]).

tinycc-native's two builds are checked to be the same bytes.

### The store directory

The rungs do depend on the store's directory. Store paths are hashed with
`/nix/store` wherever the store is ([store paths][nn-store-paths]). But GCC has
its assembler's and linker's paths compiled into its driver, and the stdenv's
wrappers name the compilers by path. Each is spelled with the store's real
directory, `C:/nix/store/...`. A store at another directory writes its own
directory there, so its rungs differ from those built at `C:\nix\store` at the
same store paths.

### Two hosts compared

The daily run builds every rung from the seed on x64 and on ARM64 Windows. Both
legs run x86 code. On ARM64 the i686 rungs run under Windows' x86 emulator, and
nova-nix and the x86_64 rungs under its x64 emulator.

Each stage records the NAR hash of each of its rungs, as its handoff's narinfo
states it ([`rung-hashes.sh`][rung-hashes]). In a run from the seed,
`Ladder (NAR hashes)` in [`seed-ladder.yml`][seed-ladder] compares the legs'
records ([`compare-rung-hashes.sh`][compare-hashes]). It fails on a rung whose
hash or store path differs between the legs, and on a rung or stage a leg did
not record. When a leg failed, it compares the stages both reached.

A match shows that a rung does not depend on its host, the processor, the
emulator or the machine. It shows nothing about ARM64 code generation, since no
rung writes ARM64 code. Nothing yet rebuilds a rung to compare it with itself.

## The process audit

A build could start a program from outside the store that no derivation names.
It could name one by an absolute path such as `C:\Windows\System32\cmd.exe`, or
by a bare name, which Windows looks up in its own directories before `PATH`. The
graph cannot show that, so each stage's CI job checks what ran
([`process-audit.sh`][audit]).

Before it builds anything, the job turns on Windows' audit of process creation,
with command lines, and makes the Security log large enough for the stage. After
its builds and checks it reads every process created since. It fails:

- on each process whose creator's image is under `C:\nix\store\` and whose own
  is not, naming both and the command line
- if the log no longer holds every event since the start
- if no program from the store started any process, since every stage starts
  some and a log with none audited nothing

Build directories are under the store, so a program a build compiled and runs
there counts as in it. [`process-audit-cases.sh`][audit-cases] runs the decision
against its cases first.

### Programs Windows starts

One program from outside the store passes: `conhost.exe`, the console host
Windows starts for a console program that has no console, which the log names
as that program's child. It runs no build's code, the program does not choose
it, and the check allows it only with the one command line Windows gives it.

Windows Error Reporting's `WerFault.exe` would be another. Windows starts it
from inside a process that meets an unhandled exception, such as a configure
test that divides by zero to see whether that raises `SIGFPE`. It can wait on a
dialog no one answers.

The job object every Windows builder runs in has
`JOB_OBJECT_LIMIT_DIE_ON_UNHANDLED_EXCEPTION`. Such a process therefore ends
with the exception's code as its exit status, and no reporter starts
([`src/Nix/Builder/Job.hs`][job]). The limit is set a moment after the builder
starts, so a crash within that moment does start the reporter, and the audit
fails and names the command that crashed.

## How CI runs the ladder

[`ladder.yml`][ladder] builds one Windows leg as a chain of eleven jobs, one
for each list in `rungs.nix`. Each builds its stage's rungs with `nova-nix
build`, runs its checks and the audit, and hands its store to the next job.
[`tests/eval/rungs.nix`][rungs-test] checks each list against the builds its
job's steps name, in order.

### The handoff between stages

Each job runs on a fresh runner, so the handoff between stages is a binary cache
([`handoff-serve.sh`][handoff]). A job serves one with nova-cache's server on
the runner's loopback, pushes its store to it and uploads it as an artifact. The
next job downloads it, serves it and names it as a substituter, and its builds
take from it what they reach.

A NAR keeps the executable bit, which nova-nix keeps on Windows in an NTFS
alternate data stream that an artifact's zip does not carry. The handoff signs
with a key of its own and is served on one leg's loopback only. The public cache
cannot be the handoff: its write token is admitted on main alone, so a pull
request's jobs could not hand each other the rungs it changes.

### What each run builds

[`seed-ladder.yml`][seed-ladder] decides once per run whether the ladder runs
and how, by the rules of [`ladder-mode.sh`][ladder-mode]:

- In substitute mode, the x64 leg's stages take from cache.novavero.ai every
  rung the cache holds and build the ones a change alters.
- In seed mode, which the daily run ([`seed.yml`][seed-yml]) uses, both legs
  build every rung from the seed. Their builds name no substituter but the
  handoff.

In substitute mode [`substitute-rungs.sh`][substitute] fails a stage if a rung
the cache holds is built all the same. nova-nix passes over a narinfo no trusted
key signs and builds instead. So a key the cache no longer signs with would
otherwise turn every run into a build from the seed that stays green.

In every mode the first stage takes every source the set fetches but Rust's from
cache.novavero.ai ([`realise-sources.sh`][realise]), and the handoff carries
them to the stages after it. A source the cache lacks is fetched from its
upstream host. So CI's sources are held to the cache's narinfos, and to their
recipes' hashes only where a narinfo states the content address ([The trust
report](#the-trust-report)).

### What main publishes

On a push to main, each stage of the x64 leg pushes what it holds to
cache.novavero.ai once its checks pass. So a stage that fails a check publishes
nothing, and the cache holds the bytes one leg's checks ran on. A user who names
the cache as a substituter downloads the ladder instead of building it, as the
README's [Windows example](../README.md#build-gnu-hello) does.

The cache's rungs are right only for a store at `C:\nix\store`. A store at
another directory computes the same store paths, and a cache answers for them,
but the cache's GCC and wrappers name `C:/nix/store` ([The store
directory](#the-store-directory)). Such a store has to build the ladder from the
seed rather than name the cache.

## Bash

The seed stdenv and the bootstrap stdenv run busybox-w32's `sh`, which is not
bash, and nixpkgs' `setup.sh` needs bash 5. The Bash stage builds GNU Bash 5.3
for x86_64 Windows with the bootstrap stdenv ([`bash`][bash]), and the stdenv
runs every build with it. It runs on the UCRT.

The stage also builds `gnumake-native`, which is the stdenv's make. `gnumake`,
compiled by TinyCC, runs a recipe that needs a shell by writing it to a batch
file whose lines end in CR LF. busybox's `sh` reads that and bash does not: bash
keeps the CR as part of each line's last word. GNU make compiled by GCC runs the
recipe as `$(SHELL) -c "<line>"`, so the stdenv's make is the bootstrap stdenv's
GCC build of the same sources.

### Bash without fork

Windows has no fork. Where bash would fork and exec a program, this bash starts
the program as a new process, with the descriptors a forked child would keep. A
program runs with its pipes and redirections, and so does a `#!` script.

A copy of the shell runs each of these: a subshell, a command or process
substitution, a pipeline holding a builtin or function, a coprocess and a
background job. The copy is a new bash.exe that takes the running shell's memory
at the same addresses and goes on from there.

How this bash behaves:

- It has no job control, which needs process groups.
- A pipeline in the foreground is waited for as a whole, so `pipefail` and
  `PIPESTATUS` work for it. One in the background gives the status of its last
  element alone.
- A builtin that writes to a pipe whose reader has gone ends as if by SIGPIPE,
  so `while :; do echo y; done | head -n 1` returns.
- `[[ string =~ regex ]]` and `BASH_REMATCH` work, with the POSIX extended regex
  of glibc that busybox-w32 carries, which matches bytes.
- A `#!` line is read as a Windows path, and `#!/bin/sh` names no file there.
- The locale is the one `LC_ALL`, `LC_*` or `LANG` names, and C where none does,
  as on Linux. The region in Windows' settings has no part in it. `POSIX` is C,
  and so is a name that the C library does not know, `C.UTF-8` among them.
- File names, arguments and the environment are UTF-8 in every locale, whatever
  Windows' ANSI code page is. In C a letter outside ASCII counts as its bytes, as
  on Linux. Windows keeps all three in UTF-16, so bytes that are not UTF-8 do not
  reach a program. Windows before version 1903 gives them in the ANSI code page,
  so a UTF-8 locale there does not open a name outside ASCII that a pattern finds.

## Import paths

A program on Windows names each DLL it imports by its file name alone. The
loader looks for it beside the program, in the system directories and on PATH. A
store has no such place: a DLL is in its package's output, and a program that
finds a DLL of the same name elsewhere first runs with it.

So the stdenv writes each DLL's store path into the file that imports it, as an
ELF RUNPATH or a Mach-O install name names where a library is. Windows, given an
absolute path for an imported DLL's name, loads that file and looks nowhere
else.

### Room for the path

The name's place in the file has no room for a path, so the linker reserves it.
binutils-native-x86_64's ld carries [`dllpath.patch`][dllpath-patch], which adds
`--enable-dllpath-section`. The flag pads each name of the import and delay
import tables to a slot of 301 bytes, the name and its terminating NUL. It lists
the slots in a `.dllpath` section ([format version 3][dllpath-section]).

Every link the stdenv's wrappers and `buildRustPackage` make passes the flag.
The bootstrap stdenv's links do not, and without the flag ld writes the bytes it
writes without the patch.

### Writing the path

[dllpath][dllpath-repo], a C program built in the Bash stage, writes a path into
a slot in place. It refuses a relative path, one longer than its slot or than
MAX_PATH, a name of another DLL, and a signed file. Its build runs its tests. It
also links a program with the patched ld and writes, strips and reverts its
slots, so a change to either side that breaks the other fails there.

The fixup's `dll-paths.sh` runs dllpath on each PE file of the output. It looks
for each DLL that is not Windows' own in the output first, then in the bin and
lib directories of each input the build runs on its host, and writes its path.
The build fails on:

- a DLL found in more than one place, or in none
- a PE file dllpath cannot read
- an input's DLL that imports one that is not Windows' own by its bare name, as
  a DLL linked without the section does, since Windows looks for that name where
  the program looks and not beside the DLL

A program the build runs before the fixup finds its inputs' DLLs on PATH.
nixpkgs' `setup.sh` puts each input's bin directory there unless the package
sets `strictDeps`.

### DLLs that are copied

A DLL is copied in two cases:

- A file linked without the section, such as a prebuilt program, has no slot to
  write. So `bundle-dlls.sh` copies the DLLs it imports beside it.
- A DLL a program loads by name with `LoadLibrary` is in no import table, so its
  package lists it in `runtimeDlls`. The fixup copies it beside each program of
  the output and records its store path in `nix-support/runtime-dlls`.

Each copy is listed in `nix-support/copied-dlls`. A package that has the output
as an input imports the DLL from its own package and not from the copy.

## Rust

`rustPlatform` ([`pkgs/build-support/rust`][rust]) builds Rust programs with
the stdenv. Its `rustc` and `cargo` are upstream's prebuilt 1.100.1 binaries
for `x86_64-pc-windows-gnu`, fetched fixed-output as `.tar.gz` archives, since
busybox's `xz` reads dictionaries of 64 MiB at most and the `.xz` archives of
`rustc` and `rust-std` use 128 MiB. The ladder does not build them.

### How rustc links

`rustc` links with the ladder's tools, not the ones upstream's toolchain brings.
Its linker is the native GCC's `gcc.exe`, run with `-C link-self-contained=no`.
So the C runtime and import libraries are the ladder's MinGW-w64, as in every
program the stdenv builds. The link line names two archives the ladder does not
install:

- `libgcc_eh.a`, five members of the native GCC's `libgcc.a` archived on their
  own. That GCC is configured `--disable-shared`, so it keeps its unwinder
  there.
- `libpthread.a`, MinGW-w64's winpthreads built static by the stdenv.

For an import a crate declares `raw-dylib`, as the standard library does for
`bcryptprimitives.dll`, `rustc` runs the native binutils' `dlltool.exe`. The
stdenv's fixup counts that DLL as one of Windows' own.

The flags are the target's, set in the environment with no `--target`, so they
apply to build scripts and procedural macros as well as to the program.

### Crates

`importCargoLock` reads a `Cargo.lock` as data and fetches each crates.io
crate it names, at the checksum the lock records, into one directory source.
A crate from a git repository comes from the commit the lock records, which
nova-nix fetches with `git` while it evaluates the package, and each repository
has a directory source of its own. `buildRustPackage` runs
`cargo build --release --frozen` against them, and refuses a crate from another
registry.

It runs cargo through `cargo auditable`, which links into each program a list of
the crates it depends on, unless the package says `auditable = false`. The
[guide](guides/rust-on-windows.md#build-and-run) says what the list can miss.
The set builds `cargo-auditable` from source, with the list off for its own
build.

cargo builds the crates where they are in the store. A program may hold the
path of a crate's directory, as one with `env!("CARGO_MANIFEST_DIR")` in a
crate does. `buildRustPackage` overwrites the hash in that path, so the program
does not keep the crates' sources in the store.

A crate whose build script compiles C or C++ through the `cc` crate gets the
native GCC's `gcc.exe` and `g++.exe` and the native binutils' `ar.exe` by their
paths. For C it gets `-std=gnu17`, as the stdenv's `gcc` gives it.

cargo reads the `.cargo/config.toml` and `.cargo/config` of every directory
above the one it runs in. A Windows build has no filesystem of its own to keep
the store's directories from holding one. So `buildRustPackage` refuses a build
when a directory above the build's has either, naming the file.

A crate's archive is in the package's `srcs`, so `sources.nix` lists it.
[`ladder-sources.nix`][ladder-sources] is the same list without the Rust
toolchain's archives and `cargo-auditable`'s sources. Only the Stdenv stage
reads those, after its push to the handoff, so no handoff carries them. That
stage also builds a Rust program with the toolchain the run's own rungs made, so
a change to a rung under the native x86_64 GCC is shown to still link Rust.

[audit-cases]: ../.github/bootstrap/process-audit-cases.sh
[audit]: ../.github/bootstrap/process-audit.sh
[bash]: ../pkgs/by-name/ba/bash/package.nix
[bootstrap-nix]: ../pkgs/stdenv/windows/bootstrap/default.nix
[builddir]: https://github.com/Novavero-AI/nova-nix/blob/main/src/Nix/Builder/BuildDir.hs
[builder]: https://github.com/Novavero-AI/nova-nix/blob/main/src/Nix/Builder.hs
[by-name]: ../pkgs/by-name
[cli]: https://novavero.ai/docs/nova-nix/cli
[compare-hashes]: ../.github/cache/compare-rung-hashes.sh
[dllpath-patch]: ../pkgs/ladder/binutils-native-x86_64/dllpath.patch
[dllpath-repo]: https://github.com/Novavero-AI/dllpath
[dllpath-section]: https://github.com/Novavero-AI/dllpath/blob/v0.1.0/docs/reference/dllpath-section.md
[fetchurl]: ../pkgs/build-support/fetchurl/default.nix
[fetchzip]: ../pkgs/build-support/fetchzip/default.nix
[gcc10]: ../pkgs/ladder/gcc10/package.nix
[gmp-patch]: ../pkgs/ladder/gcc-core/gmp-bases-digits.patch
[graph-seed-stdenv]: ../tests/graph/seed-stdenv.nix
[graph-sources]: ../tests/graph/sources.nix
[graph-stage0]: ../tests/graph/stage0-pe32.nix
[graph-tests]: ../tests/graph
[handoff]: ../.github/cache/handoff-serve.sh
[implib-patch]: ../pkgs/ladder/binutils-native-x86_64/implib-timestamp.patch
[job]: https://github.com/Novavero-AI/nova-nix/blob/main/src/Nix/Builder/Job.hs
[ladder]: ../.github/workflows/ladder.yml
[ladder-mode]: ../.github/cache/ladder-mode.sh
[ladder-sources]: ../ci/ladder-sources.nix
[mes]: ../pkgs/ladder/mes/package.nix
[nn-path-spellings]: https://github.com/Novavero-AI/nova-nix/blob/main/docs/architecture/windows.md#path-spellings
[nn-store-paths]: https://github.com/Novavero-AI/nova-nix/blob/main/docs/architecture/store-and-builds.md#store-paths
[nn-substitution]: https://github.com/Novavero-AI/nova-nix/blob/main/docs/architecture/store-and-builds.md#substitution-and-trust
[nn-windows]: https://github.com/Novavero-AI/nova-nix/blob/main/docs/architecture/windows.md
[no-build-path]: ../.github/bootstrap/no-build-path.sh
[nova-nix]: https://github.com/Novavero-AI/nova-nix
[`pkgs`]: ../pkgs
[pkgs-ladder]: ../pkgs/ladder
[prebuilt-code]: ../.github/bootstrap/prebuilt-code.sh
[realise]: ../.github/cache/realise-sources.sh
[rung-hashes]: ../.github/cache/rung-hashes.sh
[rungs]: ../ci/rungs.nix
[rungs-test]: ../tests/eval/rungs.nix
[run-tests]: ../tests/run.sh
[rust]: ../pkgs/build-support/rust
[seed-ladder]: ../.github/workflows/seed-ladder.yml
[seed-page]: https://novavero.ai/seed
[seed-stdenv]: ../pkgs/stdenv/windows/seed/default.nix
[seed-yml]: ../.github/workflows/seed.yml
[setup-hooks]: ../pkgs/stdenv/windows/setup-hooks
[source-built]: ../ci/source-built.nix
[sources]: ../ci/sources.nix
[stage0]: ../pkgs/ladder/stage0-pe32/package.nix
[stage0-check]: ../tests/stage0-windows.sh
[stage0-pe32]: https://github.com/Novavero-AI/stage0-pe32
[stage0-sources]: ../pkgs/ladder/stage0-pe32/sources.nix
[stdenv]: ../pkgs/stdenv/windows
[stdenv-nix]: ../pkgs/stdenv/windows/default.nix
[make-binary-wrapper]: ../pkgs/by-name/ma/makeBinaryWrapper/package.nix
[pkg-config]: ../pkgs/by-name/pk/pkg-config
[substitute]: ../.github/cache/substitute-rungs.sh
[test-data]: ../tests/ladder
[tinycc]: ../pkgs/ladder/tinycc/package.nix
[tinycc-common]: ../pkgs/ladder/tinycc/common.nix
[tinycc-mes]: ../pkgs/ladder/tinycc-mes/package.nix
[tinycc-native]: ../pkgs/ladder/tinycc-native/package.nix
[trust]: https://github.com/Novavero-AI/nova-nix/blob/main/src/Nix/Trust.hs
[unpack]: https://github.com/Novavero-AI/nova-nix/blob/main/src/Nix/Builder/Unpack.hs
[unused]: ../ci/unused-prebuilt.json
