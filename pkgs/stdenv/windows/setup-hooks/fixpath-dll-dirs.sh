# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: each dependency with a bin directory adds
# --fixpath-dll-dir=<its bin> to the link spec of a specs file in the build
# directory, which NIX_FIXPATH_SPECS names and the compiler drivers' wrappers
# give the driver (../wrap-bash.sh says how).  ld-fixpath then writes the
# absolute path of each DLL a program or DLL imports from a dependency into
# its import table in place of the DLL's name, so Windows loads that DLL from
# the store and no other of the same name: what an rpath does on ELF.  A
# DLL in none of them, one of Windows' own or of the toolchain, keeps its
# name, and the fixup phase bundles it as before (bundle-dlls.sh).
#
# Each section of the file appends one flag to the link spec, so a driver
# that links nothing is given none.  The spec holds the path with forward
# slashes; ld writes it with backslashes.
addFixpathDllDir() {
  local dependency="${1//\\//}"

  [[ -d "$dependency/bin" ]] || return 0
  export NIX_FIXPATH_SPECS="${NIX_BUILD_TOP//\\//}/.fixpath-dll-dirs.specs"
  printf '*link:\n+ --fixpath-dll-dir=%s/bin\n\n' "$dependency" >> "$NIX_FIXPATH_SPECS"
}

addEnvHooks "$targetOffset" addFixpathDllDir
