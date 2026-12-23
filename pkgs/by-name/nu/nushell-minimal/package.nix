# Nushell with none of its optional features, the builder of every nuStdenv
# derivation (pkgs/stdenv/nu), which needs the language and the
# commands for files and data, and no network, database or editor support.
{ nushell }:
nushell.override { minimal = true; }
