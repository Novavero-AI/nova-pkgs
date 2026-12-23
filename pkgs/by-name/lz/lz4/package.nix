# LZ4, a fast compression library and its lz4 program, built with CMake as
# nixpkgs builds it: liblz4.dll, and lz4.exe, which holds the library itself.
# The CMake project is in build/cmake of the source, so the build directory
# is not named build.
#
# cve-2025-62813.patch is the change to lib/lz4frame.c of upstream's commit
# f64efec, which nixpkgs applies: LZ4F_createCDict_advanced and
# LZ4F_getFrameInfo refuse a null pointer.  The CMake project has no tests.
#
#   nova-nix build . -A lz4
#   .\result\bin\lz4.exe --version
{
  nuStdenv,
  fetchurl,
  cmake,
}:
let
  version = "1.10.0";
in
nuStdenv.mkDerivation {
  pname = "lz4";
  inherit version;

  src = fetchurl {
    url = "https://github.com/lz4/lz4/archive/refs/tags/v${version}.tar.gz";
    name = "lz4-${version}.tar.gz";
    sha256 = "537512904744b35e232912055ccf8ec66d768639ff3abe5788d90d792ec5f48b";
  };

  patches = [ ./cve-2025-62813.patch ];

  nativeBuildInputs = [ cmake ];

  configurePhase = {
    sourceDir = "build/cmake";
    buildDir = "build-dist";
  };
  # The top directory's LICENSE names the licenses of lib and of the program,
  # whose texts are beside their sources.
  fixupPhase.extraLicenses = {
    "LICENSE.lib" = "lib/LICENSE";
    "COPYING.programs" = "programs/COPYING";
  };

  meta = {
    homepage = "https://lz4.github.io/lz4/";
    description = "Extremely fast compression algorithm";
    mainProgram = "lz4";
  };
}
