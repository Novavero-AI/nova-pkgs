# shellcheck shell=bash
# Ninja's setup hook, which a package that takes ninja as a build input
# sources: its build, check and install phases run ninja in the directory
# the configure phase leaves, as cmake's hook leaves its build directory
# with build.ninja there when this hook has set the build phase.  It is
# nixpkgs' ninja setup hook unchanged in what it does, and takes the same
# attributes: ninjaFlags, ninjaFlagsArray, checkTarget, dontUseNinjaBuild,
# dontUseNinjaCheck and dontUseNinjaInstall.
#
# ninja starts each command as a process, with no shell, so a command is a
# program by its path, as the stdenv's compilers are; a command cmake joins
# with && it runs through cmd.exe.

ninjaBuildPhase() {
  runHook preBuild

  local buildCores=1

  # Parallel building is enabled by default.
  if [[ -n "${enableParallelBuilding-1}" ]]; then
    buildCores="$NIX_BUILD_CORES"
  fi

  local flagsArray=(
    "-j$buildCores"
  )
  concatTo flagsArray ninjaFlags ninjaFlagsArray

  echoCmd 'build flags' "${flagsArray[@]}"
  TERM=dumb ninja "${flagsArray[@]}"

  runHook postBuild
}

ninjaCheckPhase() {
  runHook preCheck

  if [[ -z "${checkTarget:-}" ]]; then
    if ninja -t query test > /dev/null 2>&1; then
      checkTarget="test"
    fi
  fi

  if [[ -z "${checkTarget:-}" ]]; then
    echo "no test target found in ninja, doing nothing"
  else
    local buildCores=1

    if [[ -n "${enableParallelChecking-1}" ]]; then
      buildCores="$NIX_BUILD_CORES"
    fi

    local flagsArray=(
      "-j$buildCores"
    )
    concatTo flagsArray ninjaFlags ninjaFlagsArray checkTarget

    echoCmd 'check flags' "${flagsArray[@]}"
    TERM=dumb ninja "${flagsArray[@]}"
  fi

  runHook postCheck
}

ninjaInstallPhase() {
  runHook preInstall

  local buildCores=1

  # Parallel installing is enabled by default.
  if [[ -n "${enableParallelInstalling-1}" ]]; then
    buildCores="$NIX_BUILD_CORES"
  fi

  local flagsArray=(
    "-j$buildCores"
  )
  concatTo flagsArray ninjaFlags ninjaFlagsArray installTargets=install

  echoCmd 'install flags' "${flagsArray[@]}"
  TERM=dumb ninja "${flagsArray[@]}"

  runHook postInstall
}

if [[ -z "${dontUseNinjaBuild-}" && -z "${buildPhase-}" ]]; then
  buildPhase=ninjaBuildPhase
fi

if [[ -z "${dontUseNinjaCheck-}" && -z "${checkPhase-}" ]]; then
  checkPhase=ninjaCheckPhase
fi

if [[ -z "${dontUseNinjaInstall-}" && -z "${installPhase-}" ]]; then
  installPhase=ninjaInstallPhase
fi
