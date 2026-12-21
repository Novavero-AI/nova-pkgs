# shellcheck shell=bash
# shellcheck disable=SC2154
# The builder of package.nix: installs launcher.h, and the setup hook with
# the compiler's path and launcher.h's directory written in, each spelled
# with forward slashes, which bash and GCC both take.
export PATH=$applets/bin
out=${out//\\//}
mkdir -p "$out/include" "$out/nix-support"
cp "$launcher" "$out/include/launcher.h"

hookText=$(< "$hook")
hookText=${hookText//@cc@/${cc//\\//}}
hookText=${hookText//@include@/$out/include}
printf '%s\n' "$hookText" > "$out/nix-support/setup-hook"
