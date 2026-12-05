# nova-pkgs

[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)

Nix packages for Windows, built from source with [nova-nix]. The set builds a
toolchain from [stage0-pe32]'s seed, through GNU Mes, TinyCC and GCC 4.6.4,
10 and 16, to the native x86_64 GCC its stdenv wraps, on x64 Windows and,
under emulation, on ARM64 Windows. Its packages build on that stdenv.

Until the set moves here, it lives in nova-nix's [`pkgs/windows`].

## Contributing

Planned work is on the [Nova roadmap][roadmap] project. Please report
security issues privately through
[GitHub's vulnerability reporting](https://github.com/Novavero-AI/nova-pkgs/security/advisories/new)
rather than in a public issue.

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).

[nova-nix]: https://github.com/Novavero-AI/nova-nix
[stage0-pe32]: https://github.com/Novavero-AI/stage0-pe32
[`pkgs/windows`]: https://github.com/Novavero-AI/nova-nix/tree/main/pkgs/windows
[roadmap]: https://github.com/orgs/Novavero-AI/projects/1
