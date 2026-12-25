# Build a Rust program on Windows

`rustPlatform.buildRustPackage` in
[nova-pkgs](https://github.com/Novavero-AI/nova-pkgs) builds a Cargo project
into a Windows program with `nova-nix build`. The toolchain is the set's:
upstream's prebuilt `rustc` and `cargo` for `x86_64-pc-windows-gnu`, at the
release [`pkgs/build-support/rust/default.nix`](../../pkgs/build-support/rust/default.nix)
pins, with every program linked by the set's own GCC. You install no Rust and
no C compiler. The toolchain downloads from cache.novavero.ai, and each crate
downloads from crates.io as `Cargo.lock` pins it.

## What you need

- nova-nix 0.23.0.0 or later on Windows, installed as
  [Get started on Windows](https://github.com/Novavero-AI/nova-nix/blob/main/docs/get-started/windows.md)
  describes.
- A Cargo project with its `Cargo.lock` beside `Cargo.toml`.

## Write default.nix

Run this in the project's folder:

```powershell
nova-nix init
```

It reads the package's name and version from `Cargo.toml`, pins nova-pkgs at
the commit `nova-pkgs-unstable` is at, and writes `default.nix`, with that
commit and its hash where this one has `<commit>` and `sha256-AAAA...`:

```nix
let
  nova-pkgs = builtins.fetchTarball {
    url = "https://github.com/Novavero-AI/nova-pkgs/archive/<commit>.tar.gz";
    sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };
  pkgs = import nova-pkgs { };
in
pkgs.rustPlatform.buildRustPackage {
  pname = "my-program";
  version = "0.1.0";
  src = builtins.path {
    name = "my-program-source";
    path = ./.;
    filter = path: type: !(baseNameOf path == ".git" || builtins.elem (baseNameOf path) [ "target" "result" "result-bundle" "default.nix" ] && builtins.pathExists (dirOf path + "/Cargo.lock"));
  };
  cargoLock.lockFile = ./Cargo.lock;
}
```

Some crates look for a C library or a program that is not in the project, as
`openssl-sys`, `libsqlite3-sys` and `sdl2-sys` do. Where the build has such a
crate, `init` runs its build script in a build, which can take a few minutes,
and adds the packages of the set that it needs:

```nix
  nativeBuildInputs = [ pkgs.pkg-config ];
  buildInputs = [ pkgs.openssl ];
```

A library that the set does not have is named with the crate that needs it,
and no file is written.

Where the build would fail, for example with no `Cargo.lock`,
`init` says why and writes nothing. It leaves a `default.nix` that is there
as it is; `nova-nix init --force` replaces it.

The file is yours to edit. The build stays the same when the set moves, until
you [move the pin](https://github.com/Novavero-AI/nova-nix/blob/main/docs/guides/use-in-a-project.md#move-the-pin).
`pname` and `version` name the package. The program's file name comes from
`Cargo.toml`, not from them. `src` is the project folder without `.git` and
without the `target`, `result`, `result-bundle` and `default.nix` beside a
`Cargo.lock`, so a build with cargo of your own, a result or an edit of the
recipe does not change the source. The `Cargo.lock` in `src` must have the
content of the file `cargoLock.lockFile` names, or the build stops.

## Build and run

```powershell
nova-nix build .
.\result\bin\my-program.exe
```

The first build downloads the Rust toolchain and the crates, then compiles.
`.\result` links the output, whose `bin` holds each program the package
builds, with its debugging information stripped.

`nova-nix bundle .` copies the programs to a folder that
[runs on a PC without nova-nix](https://github.com/Novavero-AI/nova-nix/blob/main/docs/guides/run-without-a-store.md).

Each program also holds a list of the crates it depends on, with their
versions, which
[cargo-auditable](https://github.com/rust-secure-code/cargo-auditable) writes
and vulnerability scanners such as `cargo audit bin` and Trivy read.
`.\result\share\cargo-auditable\NAME.dep-v0` holds the same list for
`NAME.exe`, as JSON compressed with zlib. The list can miss a crate that is
built only because of a feature set outside the program's own package: a
feature of another workspace member, or a dependency's feature named in
`buildFeatures`, such as `engine/net`.

`auditable = false;` builds without the list. It is the way out if a build stops
because a program has no list, or with `Failed to invoke rustc!` and
`os error 206`: cargo-auditable adds to `rustc`'s command line, which Windows
limits to 32,767 characters.

## Try it on supernova

[supernova](https://github.com/Novavero-AI/supernova) is a small full-screen
animation, written as above. This builds its `v2` tag with no clone:

```console
> nova-nix build --expr 'import (builtins.fetchTarball "https://github.com/Novavero-AI/supernova/archive/v2.tar.gz")'
```

Run it. Any key skips to the end, space plays it again, and `q` quits:

```powershell
.\result\bin\supernova.exe
```

## Keep the program on your Path

```console
> nova-nix profile add ./result
```

The profile's `bin` folder is on your `Path`, so the program runs by its name:

```powershell
supernova
```

[Get started on Windows](https://github.com/Novavero-AI/nova-nix/blob/main/docs/get-started/windows.md#keep-a-program-on-your-path)
shows how to undo a change to a profile.

## Dependencies

- Crates from crates.io are fetched at the checksums `Cargo.lock` records and
  compiled with the set's toolchain, as are workspace members and path
  dependencies inside `src`.
- Crates from a git repository are taken from the commit `Cargo.lock` records,
  which nova-nix fetches with the `git` on your `Path`. A crate that includes a
  file from outside its own directory does not build. If the repository holds a
  symbolic link, fetching it needs
  [Developer Mode](https://learn.microsoft.com/en-us/windows/advanced-settings/developer-mode)
  or an administrator.
- A crate from another registry is refused, by name.
- Build scripts and procedural macros run. A build has no network and no `git`,
  so a build script that downloads something, or that asks `git` for the
  commit, fails. If the script takes the commit from a variable too, set that
  on the package: `.overrideAttrs (_: { NAME = "value"; })`. A build script
  must write only to `OUT_DIR`. Its crate's own directory is in the store,
  where other builds read it: a change to a file there fails with `Access is
  denied`, and a new file either fails too or stays there for those builds.
- A crate that compiles C or C++ sources it ships, through the `cc` crate,
  builds with nothing added from you. `buildRustPackage` gives the `cc` crate
  the set's `gcc.exe`, `g++.exe` and `ar.exe`, with `-std=gnu17` for C, and
  winpthreads' `pthread.h` and `sched.h`.
- A crate that assembles sources with NASM finds it with `pkgs.nasm` in
  `nativeBuildInputs`. `aws-lc-sys` links objects its authors prebuilt where
  it finds no NASM, and assembles its own where it does.
- A build has the tools of the set's stdenv, `rustc` and `cargo`. A library
  of the set goes in `buildInputs`, and a tool a build script runs, such as
  `pkg-config`, in `nativeBuildInputs`. `init` adds both for a build script that
  looks for them with a crate such as `pkg-config` or `cmake`, and what one looks
  for in another way is for you to add. With `nativeBuildInputs`, a CMake that
  a build script runs writes Unix Makefiles and archives with the set's `ar`,
  and `openssl-sys` looks for `pkgs.openssl` with its `vendored` feature too,
  since the set cannot build the copy that the feature brings.

## Libraries, features and tests

`buildRustPackage` takes these as nixpkgs' does. This recipe builds against
the set's zlib, with the `tls` feature of the package in place of its default
features, and runs `cargo test` before installing:

```nix
pkgs.rustPlatform.buildRustPackage {
  pname = "my-program";
  version = "0.1.0";
  src = ./.;
  cargoLock.lockFile = ./Cargo.lock;
  nativeBuildInputs = [ pkgs.pkg-config ];
  buildInputs = [ pkgs.zlib ];
  buildNoDefaultFeatures = true;
  buildFeatures = [ "tls" ];
  doCheck = true;
}
```

A crate finds a library of `buildInputs` through pkg-config or by its name,
and C compiled by the `cc` crate finds its headers. The program imports each
DLL from the store, so it runs with nothing added to your `Path`. Tests run
only with `doCheck = true`, which nixpkgs has on by default.

How the toolchain is put together is in the
[bootstrap guide](../bootstrap.md#rust).
