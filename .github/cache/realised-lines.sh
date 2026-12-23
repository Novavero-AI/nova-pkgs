# shellcheck shell=bash
# How nova-nix says on stderr what it does to make a path valid, as extended
# regular expressions for the scripts that read a build's log, which source
# this file.  Each matches both forms a release may write: a line as a build
# or a copy starts, naming the store path, and a tagged line once a derivation
# is done with, naming the derivation.  A line may end in the carriage return
# of Windows' text mode, so none is anchored at its end.  A path that was
# valid already may get no line.
#
#   BUILD_LINE   a derivation is built:
#                  building '/nix/store/HASH-NAME.drv'...
#                    [build]  NAME
#   SUBST_LINE   a path is copied, as from a cache, or a derivation's outputs
#                were substituted:
#                  copying path '/nix/store/HASH-NAME' from 'URL'...
#                    [subst]  NAME
# shellcheck disable=SC2034 # read by the scripts that source this file
readonly BUILD_LINE="^building '[^']*\.drv'|^[[:space:]]*\[build\]"
# shellcheck disable=SC2034
readonly SUBST_LINE="^copying path '|^[[:space:]]*\[subst\]"
