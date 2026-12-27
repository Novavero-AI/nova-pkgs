# Contributing to nova-pkgs

Bug reports, questions and pull requests are welcome. Use
[GitHub issues](https://github.com/Novavero-AI/nova-pkgs/issues) for bugs and
questions. Planned work is on the
[Nova roadmap](https://github.com/orgs/Novavero-AI/projects/1).

## Reporting a bug

Search the existing issues first. Include:

- the output of `nova-nix --version`, and your Windows version and
  architecture
- which nova-pkgs you built: a commit, or `<nova-pkgs>`
- the command you ran, and its full output

## Reporting a security issue

Do not open a public issue for a vulnerability. Report it privately through
[GitHub's vulnerability reporting](https://github.com/Novavero-AI/nova-pkgs/security/advisories/new).

## Submitting a pull request

You need a nova-nix that meets the [requirements](README.md#requirements),
and bash (on Windows, Git for Windows' bash). Evaluating the set works on any
system, but building packages needs Windows. From the repository root:

```console
$ nova-nix eval --expr '(import ./. { }).hello.drvPath'
$ nova-nix build . -A hello
$ bash tests/run.sh nova-nix
```

- Keep each pull request to one change.
- Comments say what the code does and why. A reference to another
  project's source, which goes stale as that project changes, belongs in
  the commit message or pull request, not in a comment.
- Draft pull requests do not run CI; mark yours ready for review to run it.
- Keep files ASCII. CI checks `.nix`, `.sh`, `.md`, `.yml` and `.json` files.
- CI checks workflow files with actionlint, and shell scripts with
  `shellcheck -S style`, except the scripts a derivation reads.
- Pull requests are rebase-merged, so each commit lands on `main` as written.
  Write commit subjects as `Area: summary`, with an area such as `Pkgs`,
  `Stdenv`, `Tests` or `CI`.

## Packages

A package is `pkgs/by-name/<first two characters of its name>/<name>/package.nix`,
a function that takes the packages it needs by name. Files it reads, such as
patches, sit next to it. The set finds packages by directory, so there is no
list to update, and `nova-nix build . -A <name>` builds one.
[Write your first package](docs/get-started/first-package.md) walks through
one, and [Bootstrap](docs/bootstrap.md) describes the toolchain underneath.

A package that nixpkgs has too goes by its name there, such as `sdl3` and
`catch2_3`, so that a recipe can take its packages from either set.

A source archive can hold prebuilt programs and libraries.
[`ci/unused-prebuilt.json`](ci/unused-prebuilt.json) lists each with why no build
uses it, and the build removes it. The seed ladder's Stdenv job fails on one the
list lacks. It also fails on a package that prebuilt programs build, which
[`ci/source-built.nix`](ci/source-built.nix) has to leave out.

A package also has its names in `pkgs/library-names.json`, which gives the
package of each name a CMake or a Cargo project can use: under `cmake` what
`find_package` takes, under `pkg-config` its modules, under `link` what the
linker's `-l` takes, and under `program` the programs it can run. The file is made from
what the packages install. With a new library or program, make it again, on
Windows:

```console
$ cp "$(nova-nix build tests/ladder/pkg-config.nix -A names --no-out-link)" pkgs/library-names.json
```

[`pkgs/find-module-names.nix`](pkgs/find-module-names.nix), written by hand, has
the names that no package installs a file for, such as `ZLIB`. `nova-nix init`
finds the libraries of a CMake project by the names in these two files alone,
which [`init/cmake-look.nix`](init/cmake-look.nix) gives it.

A rung of the seed ladder is `pkgs/ladder/<name>/package.nix`, which the set
finds the same way, and [`ci/rungs.nix`](ci/rungs.nix) lists it with its stage.

A program that only tests the set is `pkgs/test/<name>/package.nix`, and
`pkgs/test/default.nix` lists it, which makes it `tests.<name>`. A workflow step
has to build and run it.

Changing a file a derivation reads, such as a builder script, a patch or a
test fixture, changes the store path of every package that reads it, and
cache.novavero.ai serves the new paths only once `main` publishes them.

## Tests

`tests/run.sh` runs the set's tests, which its header lists. A Nix test file
passes `{ expr; expected; }` cases to `tests/lib/run-tests.nix` and evaluates
to the list of its failures, which is empty when it passes. Run one file with
`nova-nix eval --strict tests/eval/fetchurl.nix`. A Nix test sees an error
only through `builtins.tryEval`, so error messages are checked in
`tests/messages.sh`.

`tests/parity.sh` compares the set's derivation graph and fetchurl with
upstream Nix's. It needs `jq`, and upstream's `nix` and `nix-instantiate` on
`PATH` at the version the Parity (Linux) job in `.github/workflows/ci.yml`
installs:

```console
$ bash tests/parity.sh nova-nix
```

`tests/stage0-windows.sh`, `tests/hello-windows.sh` and
`tests/tinycc-windows.sh` are CI's Windows checks, and each documents its
arguments in its header.

nova-nix's CI runs these scripts, except `tests/tinycc-windows.sh`, at the
nova-pkgs commit it pins, so a change to a script's arguments, environment or
exit status needs a matching change in nova-nix's workflows.
`tests/lib/windows-check.sh` is part of each Windows check.

## Documentation

- Docs describe `main` as it is and link to the reference rather than
  repeat it. They carry no history, issue numbers or line numbers.
- CI runs the `console` blocks of the pages that
  [`docs.yml`](.github/workflows/docs.yml) lists, on Windows, so the output
  shown under a command must match exactly.

## AI-assisted contributions

AI-assisted contributions are welcome. You are responsible for everything
you submit, however it was produced.

## License

By contributing, you agree that your contributions are licensed under the
[MIT License](LICENSE). If you add material copied from another project,
list it in [NOTICE](NOTICE) with its source and license.
