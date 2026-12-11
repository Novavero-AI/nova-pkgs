# Contributing to nova-pkgs

nova-pkgs is a project of Novavero AI Inc. Issues and pull requests are
welcome.

## Ground rules

- One change per pull request.
- A draft pull request runs no CI until it is marked ready for review.
- `.nix`, `.sh`, `.md`, `.yml` and `.json` files are ASCII only.
- A file a derivation reads is part of the derivation, so a change to a
  builder script, a patch or a fixture under `pkgs/` or `tests/` changes the
  store path of every package that reads it, and the public cache serves the
  new paths only after main publishes them. Moving a file to another
  directory under the same name changes no store path, and renaming it does.

## Adding a package

A package is a directory, `pkgs/by-name/<first two characters of the
name>/<name>/package.nix`, a function of the packages it needs. Nothing lists
packages. `nova-nix build . -A <name>` builds it.

## Building and testing

You need the nova-nix the [README](README.md) names. From the repository root:

```console
> nova-nix build . -A hello
> nova-nix eval --expr '(import ./. { }).hello.drvPath'
```

Evaluation needs nothing but nova-nix and runs on any system. A build runs on
Windows, where nova-nix 0.13.0.0 and later take the toolchain from
cache.novavero.ai by default; a nova-nix with no cache, or older than
0.13.0.0 without the README's `--substituter` and `--trusted-key`, builds the
seed ladder from the seed, which takes hours.

The tests are Nix files that evaluate to `[ ]` where they pass: `tests/eval`
holds those of the set and of the files beside it, and `tests/graph` those of
the derivation graph nova-nix prints for it. `tests/run.sh` runs them with a
nova-nix that has `derivation show --recursive`. `tests/parity.sh` holds that
graph and the set's fetchurl to upstream Nix 2.36.0, which has to be on
`PATH`.

```console
> bash tests/run.sh nova-nix
> bash tests/parity.sh nova-nix
```

`tests/stage0-windows.sh` and `tests/hello-windows.sh` are the Windows checks
of CI's Stage0 and E2E (stdenv hello) jobs. Each takes the nova-nix to test,
runs in Git for Windows' bash, and states its arguments and environment in its
header, which is the interface nova-nix's CI calls at the commit of this
repository it locks, so a change to what a header states needs a matching
change there.

Each `*-cases.sh` script shows a check deciding its cases, and CI runs them
all. Run one with `bash`, for example
`bash .github/tier/classify-cases.sh`. `no-build-path-cases.sh` needs
`cygpath`, which Git for Windows' bash has.

## The pinned nova-nix

CI builds the nova-nix commit that `ci/nova-nix.json` names. A nightly canary,
`canary.yml`, runs the seed ladder with the head of nova-nix's main branch
instead, on x64 Windows, and never publishes; where that head is the pin, it
builds nothing. To move the pin,
set `rev` and the `url` that archives it, put a placeholder in `hash`, and
evaluate

```console
> nova-nix eval --expr 'builtins.fetchTarball { url = "<url>"; sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="; }'
```

whose error names the tree's hash as the one it got. Put that in `hash`. The
GHC the commit builds with is the `ghc-version` default of
`.github/actions/nova-nix/action.yml`, which CI checks against the commit's
`tested-with`.

## Commit messages

The subject is `Area: summary`, such as `Pkgs:`, `Stdenv:`, `Lib:` or `CI:`.
The body says why.

## Changelog

A user-visible change gets a file in `changelog.d/`, named after it, with one
bullet: a bold lead sentence, then why. CI checks that each fragment opens
with the bold lead.

## Docs

Docs say what is true on main, link to the reference instead of repeating it,
and carry no history, issue numbers or line numbers.

## License

Contributions are licensed under the MIT License, as the project is. You
keep the copyright to your work. AI-assisted work is welcome; you are
responsible for what you submit.
