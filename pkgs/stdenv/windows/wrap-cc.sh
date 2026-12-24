# shellcheck shell=bash
# The builder of default.nix's cc: makes the stdenv's compiler, linker and
# resource compiler wrappers in $out/bin with makeWrapper, each an .exe, and
# beside them one of each other program of binutils a build runs by name.
#
# Run by bash as the builder, which passes:
#   $applets             busybox-w32's applets, for mkdir
#   $makeBinaryWrapper   the setup hook that defines makeWrapper
#   $compilers           gcc-native-x86_64's bin directory
#   $linker              binutils-native-x86_64's ld.exe
#   $windres             binutils-native-x86_64's windres.exe
#   $binutils            binutils-native-x86_64's bin directory
#   $specs               link.specs
#   $dllpathSpecs        dllpath.specs
#
# They do what the bootstrap stdenv's do, whose templates say why:
# cc-wrapper.sh of the variables they remove and -std=gnu17, ld-wrapper.sh
# of --no-insert-timestamp and windres-wrapper.sh of the preprocessor.
# Those are scripts, since a program that starts them, busybox's sh or GNU
# make, reads their #! line, and makeWrapper needs the bash they build.
# A program that starts a compiler with CreateProcess, as cmake and ninja
# do, cannot start a script, so these are programs.
#
# Every link they make also passes ld --enable-dllpath-section, which the
# bootstrap stdenv's do not: each DLL name a program or DLL imports gets a
# slot with room for a path, which the fixup fills with the DLL's store path
# (setup-hooks/dll-paths.sh).  The compilers take it from dllpath.specs, so a
# command that links nothing gets no linker option, as link.specs says.
# shellcheck disable=SC2154

export PATH=$applets/bin
# shellcheck source=/dev/null
source "$makeBinaryWrapper/nix-support/setup-hook"

# Forward slashes, which every Windows API takes, and in which the wrappers
# name a compiler that GCC writes into what it builds.
for variable in out compilers linker windres binutils specs dllpathSpecs; do
  printf -v "$variable" '%s' "${!variable//\\//}"
done

# The variables that name directories GCC searches.
unsetSearchPaths=()
for variable in CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH COMPILER_PATH LIBRARY_PATH LPATH GCC_EXEC_PREFIX; do
  unsetSearchPaths+=(--unset "$variable")
done

# The flags come before the package's, so a package's own win.
for name in gcc cc; do
  makeWrapper "$compilers/gcc.exe" "$out/bin/$name.exe" "${unsetSearchPaths[@]}" \
    --add-flag -std=gnu17 --add-flag "-specs=$specs" --add-flag "-specs=$dllpathSpecs"
done
for name in g++ c++; do
  makeWrapper "$compilers/g++.exe" "$out/bin/$name.exe" "${unsetSearchPaths[@]}" \
    --add-flag "-specs=$specs" --add-flag "-specs=$dllpathSpecs"
done
makeWrapper "$linker" "$out/bin/ld.exe" --add-flag --no-insert-timestamp \
  --add-flag --enable-dllpath-section
makeWrapper "$windres" "$out/bin/windres.exe" "${unsetSearchPaths[@]}" \
  --add-flag --use-temp-file \
  --add-flag "--preprocessor=$compilers/gcc.exe" \
  --add-flags "--preprocessor-arg=-E --preprocessor-arg=-xc --preprocessor-arg=-DRC_INVOKED"

# The programs nixpkgs' bintools wrapper links beside its ld, and strip.  They
# take no flags.  Each is started by its own path and not through a link, so
# that dlltool finds the as beside it.
for name in addr2line ar as c++filt dlltool dllwrap elfedit gprof nm objcopy objdump ranlib readelf size strings strip windmc; do
  makeWrapper "$binutils/$name.exe" "$out/bin/$name.exe"
done
