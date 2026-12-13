# shellcheck shell=bash
# shellcheck disable=SC2154
# A setup hook: runs a package's configure script as this stdenv's builds
# need it run.
#
# configure picks the separator of PATH by running sh under a PATH split each
# way, and a PATH that bash splits at ';' names no sh, so ':' would win, which
# splits every C: directory in two.  And configure takes a program it
# searches PATH for only if test -x passes, trying each name as it is and
# then with each suffix in ac_executable_extensions; the commands on PATH are
# .exe files that bash's test does not add the suffix to.  Both are in the
# environment, which every configure reads, and not in config.site: GCC's top
# level runs the configure of each directory it builds for the build machine,
# and of each target library, with CONFIG_SITE=no-such-file, and in a native
# build the build machine is this one.
export PATH_SEPARATOR=';' ac_executable_extensions=.exe

# setup.sh rewrites each libtool script's library search path to the
# directories NIX_LDFLAGS names with -L, which nixpkgs' cc wrapper fills and
# nothing here does, so the rewrite would leave libtool no search path.
# libtool takes its search path from GCC, whose directories are in the
# store, so there is no path of the build machine's for the rewrite to
# remove.
: "${dontFixLibtool=1}"

# configure begins with #! /bin/sh, which bash looks for as \bin\sh.exe on
# the current drive, where there is none, so bash, setup.sh's CONFIG_SHELL,
# runs it, and configure writes that into the Makefiles as their SHELL.  The
# script is the package's configureScript or ./configure, as setup.sh finds
# it, which is after preConfigure has run, so this does the same.  --build
# names the platform, which configure cannot work out: config.guess reads
# uname, and busybox's names the system Windows_NT.
#
# The two words are no file, so setup.sh adds none of the flags it adds for a
# script that is: --disable-dependency-tracking, --disable-static and a
# patchShebangs of the script, a hook this stdenv does not have.  A package
# passes the flags it wants in configureFlags.
runConfigureWithBash() {
  : "${configureScript=}"
  if [[ -z "$configureScript" && -x ./configure ]]; then
    configureScript=./configure
  fi

  if [[ -f "$configureScript" ]]; then
    configureScript="$CONFIG_SHELL $configureScript"
    prependToVar configureFlags "--build=$buildTriple"
  fi
}

preConfigureHooks+=(runConfigureWithBash)
