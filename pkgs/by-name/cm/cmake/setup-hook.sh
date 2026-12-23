# shellcheck shell=bash
# shellcheck disable=SC2154
# CMake's setup hook, which a package that takes cmake as a build input
# sources: its configure phase runs cmake in a build directory, and make
# builds and installs from the Makefiles cmake writes there, with the
# stdenv's own buildPhase and installPhase.  With ninja among the build
# inputs too, ninja's setup hook sets the build phase, so cmake writes
# build.ninja files and ninja builds and installs from them, as nixpkgs
# chooses the generator.  It is nixpkgs' cmake setup hook
# made for this stdenv, and takes the same attributes: cmakeFlags,
# cmakeBuildDir, cmakeDir, dontUseCmakeBuildDir, dontUseCmakeConfigure,
# cmakeBuildType, dontAddPrefix and shareDocName.  It differs as Windows
# makes it:
#
#   - Without ninja the generator is Unix Makefiles, which Windows' cmake
#     does not choose by default: its Makefiles run their commands with the
#     stdenv's bash and GNU make, and name a path C:/..., which both take.
#   - windres is given to cmake beside the compilers, by WINDRES, since cmake
#     enables it for each C and C++ project on Windows.
#   - A list cmake reads from the environment is separated by ';', as a
#     Windows path holds a ':'.  Each dependency is on CMAKE_PREFIX_PATH,
#     where find_package, find_library, find_path and find_program look.
#     nixpkgs patches in NIXPKGS_CMAKE_PREFIX_PATH so that programs are not
#     looked for there; a dependency's programs are this stdenv's to find.
#   - A dependency's include directory is given to the compiler as the
#     stdenv gives it to every build, on CPPFLAGS (dependency-flags.sh),
#     which cmake does not read, so it is added to the C and C++ flags.  The
#     -L of LDFLAGS cmake reads itself.

# CMake takes CMAKE_SYSTEM_PROCESSOR from PROCESSOR_ARCHITECTURE, which
# Windows sets in every session and a build's environment does not hold.
# Without it the processor is empty, which a project that chooses sources by
# processor refuses.
export PROCESSOR_ARCHITECTURE=AMD64

# Adds the dependency to CMAKE_PREFIX_PATH, separated by ';', once.
addCMakeParams() {
  local dependency="${1//\\//}"

  case ";${CMAKE_PREFIX_PATH-};" in
    *";$dependency;"*) ;;
    *) export CMAKE_PREFIX_PATH="${CMAKE_PREFIX_PATH-}${CMAKE_PREFIX_PATH:+;}$dependency" ;;
  esac
}

# The project's name as its CMakeLists.txt's first project() call gives it,
# for its documentation directory, as GNU's guidelines name one.  An
# argument that is no plain name, such as a variable's reference, gives
# way to pname, or to name less its version.
cmakeShareDocName() {
  local cmakeLists="$1" docName=

  if [[ -f "$cmakeLists" ]]; then
    docName=$(sed -n 's/^[[:space:]]*[Pp][Rr][Oo][Jj][Ee][Cc][Tt][[:space:]]*([[:space:]]*"\{0,1\}\([^[:space:]")]*\).*/\1/p' "$cmakeLists" | head -n 1)
  fi
  if [[ -z "$docName" || "$docName" == *[!a-zA-Z0-9_+-]* ]]; then
    if [[ -n "${pname-}" ]]; then
      docName=$pname
    else
      docName=${name%%-[!a-zA-Z]*}
    fi
  fi
  echo "$docName"
}

cmakeConfigurePhase() {
  runHook preConfigure

  : "${cmakeBuildDir:=build}"

  export CTEST_OUTPUT_ON_FAILURE=1
  if [[ -n "${enableParallelChecking-1}" ]]; then
    export CTEST_PARALLEL_LEVEL=$NIX_BUILD_CORES
  fi

  if [[ -z "${dontUseCmakeBuildDir-}" ]]; then
    mkdir -p "$cmakeBuildDir"
    cd "$cmakeBuildDir" || exit 1
    : "${cmakeDir:=..}"
  else
    : "${cmakeDir:=.}"
  fi

  # The hook's flags are words of an array, as some hold a space, which a
  # word of cmakeFlags, a string unless the package sets __structuredAttrs,
  # cannot.
  local flagsArray=()

  if [[ -z "${dontAddPrefix-}" ]]; then
    flagsArray+=("-DCMAKE_INSTALL_PREFIX=$prefix")
  fi

  flagsArray+=("-DCMAKE_C_COMPILER=$CC")
  flagsArray+=("-DCMAKE_CXX_COMPILER=$CXX")
  flagsArray+=("-DCMAKE_RC_COMPILER=$WINDRES")
  flagsArray+=("-DCMAKE_AR=$AR")
  flagsArray+=("-DCMAKE_RANLIB=$RANLIB")
  flagsArray+=("-DCMAKE_STRIP=$STRIP")
  # Ninja where ninja's setup hook builds the package, as nixpkgs' hook
  # chooses it, and Unix Makefiles otherwise.
  if [[ "${buildPhase-}" == ninjaBuildPhase ]]; then
    flagsArray+=("-GNinja" "-DCMAKE_MAKE_PROGRAM=$(command -v ninja)")
  else
    flagsArray+=("-GUnix Makefiles" "-DCMAKE_MAKE_PROGRAM=$(command -v make)")
  fi
  # cmake adds CFLAGS, CXXFLAGS, LDFLAGS and RCFLAGS from the environment to
  # these, so a package's own flags still come through.
  flagsArray+=("-DCMAKE_C_FLAGS_INIT=${CPPFLAGS-}")
  flagsArray+=("-DCMAKE_CXX_FLAGS_INIT=${CPPFLAGS-}")

  # The install directories GNUInstallDirs names, which a package that
  # includes it installs to and writes into the files it installs.
  if [[ -z "${shareDocName-}" ]]; then
    local shareDocName
    shareDocName=$(cmakeShareDocName "$cmakeDir/CMakeLists.txt")
  fi
  flagsArray+=("-DCMAKE_INSTALL_BINDIR=${!outputBin}/bin")
  flagsArray+=("-DCMAKE_INSTALL_SBINDIR=${!outputBin}/sbin")
  flagsArray+=("-DCMAKE_INSTALL_INCLUDEDIR=${!outputDev}/include")
  flagsArray+=("-DCMAKE_INSTALL_MANDIR=$prefix/share/man")
  flagsArray+=("-DCMAKE_INSTALL_INFODIR=$prefix/share/info")
  flagsArray+=("-DCMAKE_INSTALL_DOCDIR=$prefix/share/doc/$shareDocName")
  flagsArray+=("-DCMAKE_INSTALL_LIBDIR=$prefix/lib")
  flagsArray+=("-DCMAKE_INSTALL_LIBEXECDIR=$prefix/libexec")
  flagsArray+=("-DCMAKE_INSTALL_LOCALEDIR=$prefix/share/locale")

  # Tests are built only when they are run.
  if [[ -z "${doCheck-}" ]]; then
    flagsArray+=("-DBUILD_TESTING=OFF")
  fi

  flagsArray+=("-DCMAKE_BUILD_TYPE=${cmakeBuildType:-Release}")

  # Neither the user's package registry nor the system's, which are in the
  # registry of the machine and not in the build's inputs.
  flagsArray+=("-DCMAKE_EXPORT_NO_PACKAGE_REGISTRY=ON")
  flagsArray+=("-DCMAKE_FIND_USE_PACKAGE_REGISTRY=OFF")
  flagsArray+=("-DCMAKE_FIND_USE_SYSTEM_PACKAGE_REGISTRY=OFF")

  # The package's own flags follow the hook's, so its own -D wins.
  concatTo flagsArray cmakeFlags cmakeFlagsArray

  echoCmd 'cmake flags' "${flagsArray[@]}"

  cmake "$cmakeDir" "${flagsArray[@]}"

  if ! [[ -v enableParallelBuilding ]]; then
    enableParallelBuilding=1
    echo "cmake: enabled parallel building"
  fi
  if [[ "$enableParallelBuilding" -ne 0 ]]; then
    export CMAKE_BUILD_PARALLEL_LEVEL=$NIX_BUILD_CORES
  fi

  if ! [[ -v enableParallelInstalling ]]; then
    enableParallelInstalling=1
    echo "cmake: enabled parallel installing"
  fi

  runHook postConfigure
}

if [[ -z "${dontUseCmakeConfigure-}" && -z "${configurePhase-}" ]]; then
  configurePhase=cmakeConfigurePhase
fi

addEnvHooks "$targetOffset" addCMakeParams
