# shellcheck shell=bash
# The builder of default.nix's cc: makes the stdenv's compiler, linker and
# resource compiler wrappers in $out/bin with makeWrapper, each an .exe.
#
# Run by bash as the builder, which passes:
#   $applets             busybox-w32's applets, for mkdir
#   $makeBinaryWrapper   the setup hook that defines makeWrapper
#   $compilers           gcc-native-x86_64's bin directory
#   $linker              binutils-native-x86_64's ld.exe
#   $windres             binutils-native-x86_64's windres.exe
#   $specs               link.specs
#
# They do what the bootstrap stdenv's do, whose templates say why:
# cc-wrapper.sh of the variables they remove and -std=gnu17, ld-wrapper.sh
# of --no-insert-timestamp and windres-wrapper.sh of the preprocessor.
# Those are scripts, since a program that starts them, busybox's sh or GNU
# make, reads their #! line, and makeWrapper needs the bash they build.
# A program that starts a compiler with CreateProcess, as cmake and ninja
# do, cannot start a script, so these are programs.
# shellcheck disable=SC2154

export PATH=$applets/bin
# shellcheck source=/dev/null
source "$makeBinaryWrapper/nix-support/setup-hook"

# Forward slashes, which every Windows API takes, and in which the wrappers
# name a compiler that GCC writes into what it builds.
for variable in out compilers linker windres specs; do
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
    --add-flag -std=gnu17 --add-flag "-specs=$specs"
done
for name in g++ c++; do
  makeWrapper "$compilers/g++.exe" "$out/bin/$name.exe" "${unsetSearchPaths[@]}" \
    --add-flag "-specs=$specs"
done
makeWrapper "$linker" "$out/bin/ld.exe" --add-flag --no-insert-timestamp
makeWrapper "$windres" "$out/bin/windres.exe" "${unsetSearchPaths[@]}" \
  --add-flag --use-temp-file \
  --add-flag "--preprocessor=$compilers/gcc.exe" \
  --add-flags "--preprocessor-arg=-E --preprocessor-arg=-xc --preprocessor-arg=-DRC_INVOKED"
