# Write your first package

A package is a Nix expression that names its source and says how to build it.
This page writes one for a small C program, builds it with the stdenv of
[nova-pkgs](../../README.md), its standard build environment of a compiler, a
shell and the usual build steps, runs it and keeps it on your `Path`.

## What you need

nova-nix 0.16.0.0 or later on Windows, installed as
[Get started on Windows](https://github.com/Novavero-AI/nova-nix/blob/main/docs/get-started/windows.md)
describes. You need no compiler: the stdenv brings GCC.

## Write the program

In PowerShell, make a folder for the package, with one for its source in it, and
go into it:

```console
> mkdir hello-c\src
> cd hello-c
```

Save this as `src\hello.c`:

```c file="src/hello.c"
#include <stdio.h>

int main(void)
{
    puts("Hello from my first package!");
    return 0;
}
```

## Write the package

Save this as `default.nix` in `hello-c`:

```nix file="default.nix"
let
  pkgs = import <nova-pkgs> { };
in
pkgs.stdenv.mkDerivation {
  pname = "hello-c";
  version = "1.0";
  src = ./src;
  buildPhase = ''
    gcc -o hello-c.exe hello.c
  '';
  installPhase = ''
    mkdir -p "$out/bin"
    cp hello-c.exe "$out/bin"
  '';
}
```

`<nova-pkgs>` is the package set, and `pkgs.stdenv.mkDerivation` makes a
package from a name, a version and a source. `src = ./src;` is the folder
beside `default.nix`: the stdenv copies it into a build folder and runs the
phases there. `buildPhase` and `installPhase` are shell commands, which
bash runs in place of the stdenv's own build and install phases. `gcc`
compiles the program, and `$out` is where the package installs, with its
programs in `bin`.

## Build and run

```console
> nova-nix build .
> .\result\bin\hello-c.exe
Hello from my first package!
```

`nova-nix build .` builds the `default.nix` in the current folder. It
downloads what cache.novavero.ai holds, builds anything it lacks, and links
the output from `.\result`.

## Keep it on your Path

```console
> nova-nix profile add ./result
> hello-c
Hello from my first package!
```

The profile's `bin` folder is on your `Path`, and a change to a profile can
be undone, as
[Get started on Windows](https://github.com/Novavero-AI/nova-nix/blob/main/docs/get-started/windows.md#keep-a-program-on-your-path)
shows.

## Where to go next

- [Build a Rust program on Windows](../guides/rust-on-windows.md): pin
  nova-pkgs at a commit, so the build does not change when the set does, and
  build a Cargo project.
- [Build a CMake project on Windows](../guides/cmake-on-windows.md): have
  `nova-nix init` write the recipe of a C or C++ project.
- [Adding a package](../../CONTRIBUTING.md#packages): a package in the
  set is a `package.nix` that is a function of the packages it needs, such as
  `{ stdenv, fetchurl }:`.
- [`pkgs/test/greeter/package.nix`](../../pkgs/test/greeter/package.nix):
  a C program that links a library from another package, through `buildInputs`.
