# Build a CMake project on Windows

`nova-nix init` writes the recipe of a C or C++ project that builds with
CMake, and `nova-nix build` builds it into Windows programs. The compiler,
CMake, Ninja and the libraries are those of
[nova-pkgs](https://github.com/Novavero-AI/nova-pkgs), so you install none of
them.

## What you need

- nova-nix 0.22.0.0 or later on Windows, installed as
  [Get started on Windows](https://github.com/Novavero-AI/nova-nix/blob/main/docs/get-started/windows.md)
  describes.
- A project with a `CMakeLists.txt`, in a folder of this PC and not on a
  network share.
- Its git submodules checked out, if it has any:
  `git submodule update --init --recursive`.

## Write default.nix

Run this in the project's folder:

```powershell
nova-nix init
```

It runs the project's CMake files in a build, to learn from CMake which
libraries the project needs and what it builds. That can take a few minutes.
Then it writes `default.nix`, with the commit it pins and its hash where this one
has `<commit>` and `sha256-AAAA...`:

```nix
let
  nova-pkgs = builtins.fetchTarball {
    url = "https://github.com/Novavero-AI/nova-pkgs/archive/<commit>.tar.gz";
    sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };
  pkgs = import nova-pkgs { };
in
pkgs.stdenv.mkDerivation {
  pname = "my-game";
  version = "0.1.0";
  src = builtins.path {
    name = "source";
    path = ./.;
    # ...
  };
  nativeBuildInputs = [ pkgs.cmake pkgs.ninja ];
  buildInputs = [ pkgs.SDL3 ];
}
```

The file is yours to edit. The build stays the same when the set moves, until
you [move the pin](https://github.com/Novavero-AI/nova-nix/blob/main/docs/guides/use-in-a-project.md#move-the-pin).

Libraries that the project downloads through `FetchContent` are in the recipe
too, each pinned by its commit or its hash.

`init` prints a note for each thing the recipe leaves out, such as an optional
library CMake did not find or a program the install rules skip. Where it
cannot write a recipe that builds, it says why and writes nothing. The usual
reason is a library that nova-pkgs does not have.

## Build and run

```powershell
nova-nix build .
.\result\bin\my-game.exe
```

`.\result` links the output, whose `bin` holds the programs and the project's
own DLLs. The build is a Release build unless the recipe sets
`cmakeBuildType`.

`nova-nix bundle .` copies the programs to a folder that
[runs on a PC without nova-nix](https://github.com/Novavero-AI/nova-nix/blob/main/docs/guides/run-without-a-store.md).

## Set the project's options

The project's `CMakeLists.txt` decides how it is compiled, warnings and
optimizations included. `cmakeFlags` passes options to it, as `cmake` takes
them on its command line:

```nix
  cmakeFlags = [ "-DMY_GAME_BUILD_TOOLS=OFF" ];
```

An option can change what the project needs. Give it to `init` to have the
recipe follow, which then holds it in `cmakeFlags`:

```powershell
nova-nix init --force -DMY_GAME_BUILD_TOOLS=OFF
```

`--force` replaces `default.nix`, your edits included.

## When a warning stops the build

A project that turns warnings into errors stops on a warning that the set's
GCC gives and the compiler you use elsewhere does not. The build prints the
file and the line. Change the code, or, for a project that is not yours, turn
its option off in `cmakeFlags`.

## When the project changes

A build reads the project's files as they are, so a change to the code needs
nothing but `nova-nix build .` again. Run `nova-nix init --force` when the
project needs another library, moves a download to another version, or builds
another program.
