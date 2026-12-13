# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: makes each dependency's headers and libraries visible to the
# compiler and the linker, and nothing else's.  nixpkgs' cc wrapper does this
# from its own hook, by variables it reads; this stdenv's wrappers read none
# and unset those GCC reads (../cc-wrapper.sh says why), so a dependency's
# include directory goes on CPPFLAGS as -I and its lib directory on LDFLAGS as
# -L, which configure reads and a makefile's rules pass on.
#
# setup.sh calls an env hook once for each role a dependency can have, so this
# adds a flag the build does not have yet.
addDependencyFlags() {
  local dependency="$1"

  if [[ -d "$dependency/include" && " ${CPPFLAGS-} " != *" -I$dependency/include "* ]]; then
    export CPPFLAGS="${CPPFLAGS-}${CPPFLAGS:+ }-I$dependency/include"
  fi
  if [[ -d "$dependency/lib" && " ${LDFLAGS-} " != *" -L$dependency/lib "* ]]; then
    export LDFLAGS="${LDFLAGS-}${LDFLAGS:+ }-L$dependency/lib"
  fi
}

addEnvHooks "$targetOffset" addDependencyFlags
