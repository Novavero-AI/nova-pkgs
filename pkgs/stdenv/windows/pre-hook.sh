# shellcheck shell=bash
# The stdenv's preHook, which stdenv-builder.sh writes into $out/setup ahead
# of setup.sh, so that these commands run before setup.sh reads anything of
# the build's environment.
#
# The builder spells the store directory C:\nix\store, so a store path in the
# environment is C:\nix\store/<hash>-<name>, and the build directory nova-nix
# names is spelled with backslashes throughout.  A backslash starts an escape
# in a sed script, a C string and a word the shell reads twice, which
# configure and make both do with these paths, and bash, busybox and every
# Windows API take '/' as well, so the paths the build reads, the package's
# and the tools', are respelled with forward slashes here, before setup.sh
# splits a list of them into words, tests a file or sources it.  Only the
# builder's two spellings are respelled, the store directory and the build
# directory, so a backslash a package writes on purpose, as in
# --program-prefix=a\b, stays.  The exception is an output's path, which
# nova-nix spells C:\nix\store\<hash>-<name>, with a backslash after the
# store directory too, and which no package writes a backslash into on
# purpose, so every backslash of it is respelled.  A store path a package
# writes into makeFlags, a phase or any other attribute this does not name
# keeps the builder's spelling.  bash's own working directory is spelled with
# forward slashes already.
builderStoreDir=$NIX_STORE
builderBuildDir=$NIX_BUILD_TOP

respellPaths() {
  local variable value
  for variable in "$@"; do
    [[ -v "$variable" ]] || continue
    value=${!variable}
    # The build directory first: it lies under the store directory.
    value=${value//"$builderBuildDir"/"${builderBuildDir//\\//}"}
    value=${value//"$builderStoreDir"/"${builderStoreDir//\\//}"}
    printf -v "$variable" '%s' "$value"
  done
}

# forwardSlashes VARIABLE...: each variable's value with every backslash
# respelled as a forward slash.
forwardSlashes() {
  local variable value
  for variable in "$@"; do
    [[ -v "$variable" ]] || continue
    value=${!variable}
    printf -v "$variable" '%s' "${value//\\//}"
  done
}

# What the builder sets: the build directory and the store.
respellPaths NIX_BUILD_TOP NIX_STORE TMPDIR TEMPDIR TMP TEMP

# The sources, the patches and the dependencies, whose words setup.sh reads
# as store paths.
respellPaths src srcs patches
respellPaths buildInputs nativeBuildInputs propagatedBuildInputs propagatedNativeBuildInputs
respellPaths depsBuildBuild depsBuildBuildPropagated depsBuildTarget depsBuildTargetPropagated
respellPaths depsHostHost depsHostHostPropagated depsTargetTarget depsTargetTargetPropagated

# The tools this stdenv sets, which the phases pass to programs, and the
# flags configure writes into Makefiles and C strings, as GCC's does the
# --with-as and --with-ld it is built with, and the install prefix and the
# configure script a package names.
respellPaths CONFIG_SITE AR OBJDUMP RANLIB STRIP DLLPATH dllSearchPath configureFlags prefix configureScript

# Each output's path, which setup.sh reads as $out and $prefix, and which
# configure writes into the Makefiles it generates, where the backslash before
# the hash would start an escape.
# shellcheck disable=SC2086
forwardSlashes ${outputs:-out}

# The outputs setup.sh writes a package's setup hook, its propagated inputs
# and its user environment packages to: a package's dev and bin outputs when
# it has them, else out, as nixpkgs' multiple-outputs.sh chooses, whose other
# work, moving files between outputs, this stdenv does not do.
if [[ -z "${outputDev:-}" ]]; then
  if [[ -n "${dev:-}" ]]; then outputDev=dev; else outputDev=out; fi
fi
if [[ -z "${outputBin:-}" ]]; then
  if [[ -n "${bin:-}" ]]; then outputBin=bin; else outputBin=out; fi
fi

# nixpkgs' preHook for a host that is neither ELF nor Mach-O.  setup.sh adds
# a self rpath for $out to NIX_LDFLAGS unless this is set, and a PE image has
# no rpath.
export NIX_NO_SELF_RPATH=1

# busybox's sh runs its own applet for a command that names one before it
# searches PATH, and busybox has a make; the build's make is GNU make.  A
# busybox sh a build starts, as a phase's sh script or a make recipe's
# #!/bin/sh script, reads this to leave make to PATH.
export BB_OVERRIDE_APPLETS=make
