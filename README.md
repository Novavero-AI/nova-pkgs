# nova-pkgs

[![CI](https://github.com/Novavero-AI/nova-pkgs/actions/workflows/ci.yml/badge.svg)](https://github.com/Novavero-AI/nova-pkgs/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

nova-pkgs is a Nix package set for Windows, built from source with
[nova-nix]. It builds a toolchain from [stage0-pe32]'s seed, through GNU Mes,
TinyCC and GCC 4.6.4, 10 and 16, to the native x86_64 GCC its stdenv wraps,
on x64 Windows and, under emulation, on ARM64 Windows. Its packages build on
that stdenv. The [bootstrap guide][bootstrap] covers what the build trusts,
each rung, and how CI runs and checks the ladder.

The set is a function of `config` and `overlays`. Its packages take their
dependencies by name through `callPackage`, and a package has `override` and
`overrideAttrs`.

## Requirements

A nova-nix built from the commit [`ci/nova-nix.json`](ci/nova-nix.json) names,
or a later one, installed as [its README][nova-nix] describes. CI builds and
tests the set with that commit. The entry aborts, naming them, when the
evaluator lacks a builtin the set calls.

## Build GNU Hello on Windows

On Windows, nova-nix 0.14.0.0 and later find `<nova-pkgs>` on their default
search path and substitute from cache.novavero.ai, so no clone and no flag is
needed:

```console
> nova-nix build '<nova-pkgs>' -A hello
> .\result\bin\hello.exe
Hello, world!
```

`<nova-pkgs>` is the archive of the `nova-pkgs-unstable` branch, which follows
main to each commit whose toolchain the public cache serves, so the build
downloads the toolchain and builds only what the cache lacks. The cache holds what CI builds for a store at `C:\nix\store`.

A project pins a commit of the set instead, with the hash of its archive:

```nix
let
  pkgs = import (builtins.fetchTarball {
    url = "https://github.com/Novavero-AI/nova-pkgs/archive/<commit>.tar.gz";
    sha256 = "<hash>";
  }) { };
in
pkgs.hello
```

In a clone, `nova-nix build . -A hello` builds the checkout. With
`substituters =` in nix.conf the build starts from the seed instead, which
takes hours. nova-nix 0.13.0.0 names the set on the command line, with
`--nix-path nova-pkgs=https://github.com/Novavero-AI/nova-pkgs/archive/nova-pkgs-unstable.tar.gz`,
and an older nova-nix names the cache too: `--substituter
https://cache.novavero.ai --trusted-key
cache.novavero.ai-1:9gQ7tLWMM+2tdC9H5sKMJltDIPfD7X2GWlZe8Aa8hHQ=`.

`-A` selects a package of the set, and `nova-nix build . -A stage0-pe32.hex0`
builds the first link of the chain.

## Overlays and config

`default.nix` takes `config` and `overlays`. Each overlay is applied in turn,
and its `final` is the set with every overlay in. A package reads `config` as
`pkgs.config`. The set reads neither the environment nor the home directory,
so evaluating it is pure.

```nix
import ./. {
  overlays = [
    (final: prev: {
      hello = prev.hello.overrideAttrs (old: { name = "hello-patched"; });
    })
  ];
}
```

## Contributing

See [CONTRIBUTING.md]. Planned work is on the [Nova roadmap][roadmap]
project. Please report security issues privately through
[GitHub's vulnerability reporting](https://github.com/Novavero-AI/nova-pkgs/security/advisories/new)
rather than in a public issue.

## License

MIT. See [LICENSE] and [NOTICE].

[nova-nix]: https://github.com/Novavero-AI/nova-nix
[stage0-pe32]: https://github.com/Novavero-AI/stage0-pe32
[bootstrap]: docs/bootstrap.md
[CONTRIBUTING.md]: CONTRIBUTING.md
[LICENSE]: LICENSE
[NOTICE]: NOTICE
[roadmap]: https://github.com/orgs/Novavero-AI/projects/1
