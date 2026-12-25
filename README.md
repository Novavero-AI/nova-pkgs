# nova-pkgs

[![CI](https://github.com/Novavero-AI/nova-pkgs/actions/workflows/ci.yml/badge.svg)](https://github.com/Novavero-AI/nova-pkgs/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-MIT%2C%20see%20NOTICE-blue)](https://github.com/Novavero-AI/nova-pkgs/blob/main/NOTICE)

nova-pkgs is a Nix package set for Windows, built from source with
[nova-nix](https://github.com/Novavero-AI/nova-nix). Its C and C++ toolchain
starts from the seed of [stage0-pe32](https://github.com/Novavero-AI/stage0-pe32)
and climbs through GNU Mes, TinyCC and GCC 4.6.4, 10 and 16 to the native
x86_64 GCC its stdenv wraps. It builds on x64 Windows and, under emulation, on
ARM64 Windows.

## Build GNU Hello

On Windows, with nova-nix 0.16.0.0 or later installed:

```console
> nova-nix build '<nova-pkgs>' -A hello
> .\result\bin\hello.exe
Hello, world!
```

`<nova-pkgs>` is the archive of the `nova-pkgs-unstable` branch, which follows
main to each commit whose toolchain and packages cache.novavero.ai serves, so
building one of the set's packages downloads it.

It holds build tools such as CMake, Ninja, Perl and Python, libraries such as
zlib, OpenSSL and curl, and packages for games and graphics such as SDL3, GLFW
and the Vulkan loader.
[`pkgs/by-name`](https://github.com/Novavero-AI/nova-pkgs/tree/main/pkgs/by-name)
has a folder for each.

[`nova-pkgs-unstable.json`](https://raw.githubusercontent.com/Novavero-AI/nova-pkgs/channels/nova-pkgs-unstable.json),
on the branch `channels`, says what `nova-pkgs-unstable` holds: `version`, the
format's version, which is 1; `channel`; `revision`, the commit; `sha256`,
which `builtins.fetchTarball` takes for that commit's archive; `compilers`, the
version of `gcc` and of `rustc`; and `packages`, each attribute a project can
add, with its `version`, `description`, `group` and, where it has them,
`homepage` and `mainProgram`. The branch's history holds the file of each
earlier commit.

## Documentation

- [Write your first package](https://github.com/Novavero-AI/nova-pkgs/blob/main/docs/get-started/first-package.md):
  package a small C program, build it with the set's stdenv and keep it on
  your `Path`.
- [Build a Rust program on Windows](https://github.com/Novavero-AI/nova-pkgs/blob/main/docs/guides/rust-on-windows.md):
  build a Cargo project with the set's Rust toolchain.
- [Build a CMake project on Windows](https://github.com/Novavero-AI/nova-pkgs/blob/main/docs/guides/cmake-on-windows.md):
  build a C or C++ project with the set's GCC, CMake and libraries.
- [Pin a package set in a project](https://github.com/Novavero-AI/nova-nix/blob/main/docs/guides/use-in-a-project.md):
  pin a commit of the set.
- [Bootstrap](https://github.com/Novavero-AI/nova-pkgs/blob/main/docs/bootstrap.md):
  what the build trusts, each rung of the ladder, and how CI runs and checks
  it.

## Requirements

nova-nix 0.16.0.0 or later. CI builds and tests the toolchain with the commit
[`ci/nova-nix.json`](https://github.com/Novavero-AI/nova-pkgs/blob/main/ci/nova-nix.json)
names. The entry aborts, naming them, when the evaluator lacks a builtin the
set calls.

## The set

`default.nix` takes `config` and `overlays`. Each overlay is applied in turn,
and its `final` is the set with every overlay in. A package reads `config` as
`pkgs.config`, takes its dependencies by name through `callPackage`, and has
`override` and `overrideAttrs`. The set reads neither the environment nor the
home directory, so evaluating it is pure.

```nix
import ./. {
  overlays = [
    (final: prev: {
      hello = prev.hello.overrideAttrs (old: { name = "hello-patched"; });
    })
  ];
}
```

`pkgs.pc` takes the settings of a Windows user's PC, programs, files,
environment variables and registry values, and makes the plan that `nova-nix pc`
applies.
[`pc/default.nix`](https://github.com/Novavero-AI/nova-pkgs/blob/main/pc/default.nix)
and
[`pc/named-settings.nix`](https://github.com/Novavero-AI/nova-pkgs/blob/main/pc/named-settings.nix)
describe the settings, and
[Set up a Windows PC from a file](https://github.com/Novavero-AI/nova-nix/blob/main/docs/guides/windows-settings.md)
shows how to use it. `nova-nix pc` needs nova-nix 0.21.0.0 or later, and
0.23.0.0 for programs.

In a clone, `nova-nix build . -A hello` builds the checkout, and
`nova-nix build . -A stage0-pe32.hex0` builds the first rung of the ladder.
With `substituters =` in nix.conf the build starts from the seed, which takes
hours.

## Contributing

See [CONTRIBUTING.md](https://github.com/Novavero-AI/nova-pkgs/blob/main/CONTRIBUTING.md).
Planned work is on the [Nova roadmap](https://github.com/orgs/Novavero-AI/projects/1).
Report security issues privately through
[GitHub's vulnerability reporting](https://github.com/Novavero-AI/nova-pkgs/security/advisories/new),
not in a public issue.

## License

MIT, except the files and patches that
[NOTICE](https://github.com/Novavero-AI/nova-pkgs/blob/main/NOTICE) names as
under another license. See
[LICENSE](https://github.com/Novavero-AI/nova-pkgs/blob/main/LICENSE).
