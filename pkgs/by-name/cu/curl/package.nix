# curl, the program and libcurl, built with CMake, as libcurl.dll with a
# static libcurl.a beside its import library.
#
# HTTPS is Windows' own Schannel, with the certificates Windows trusts, so
# curl needs no TLS library and no file of certificates.  zlib and brotli
# decompress what a server sends, and curl's build finds brotli with
# pkg-config.  libcurl.pc requires both, so a package that takes curl takes
# them with it.
#
# HTTP/2, international domain names, the public suffix list and SSH need
# libraries that are not in the set.  The manual, the man pages and the tests
# need Perl, which this build does without, so the check after the install runs
# the program it installed.
#
# LDAP is off, as nixpkgs has it by default.
{
  stdenv,
  fetchurl,
  cmake,
  pkg-config,
  brotli,
  zlib,
}:
let
  version = "8.24.0";
in
stdenv.mkDerivation {
  pname = "curl";
  inherit version;

  src = fetchurl {
    url = "https://curl.se/download/curl-${version}.tar.xz";
    sha256 = "fc2186817a3966cc99567da5d7284bcd5ed0538d654a634f666ebeeeebe4b174";
  };

  nativeBuildInputs = [
    cmake
    pkg-config
  ];
  propagatedBuildInputs = [
    brotli
    zlib
  ];

  cmakeFlags = [
    "-DBUILD_STATIC_LIBS=ON"
    "-DBUILD_EXAMPLES=OFF"
    "-DCURL_USE_SCHANNEL=ON"
    "-DCURL_ZLIB=ON"
    "-DCURL_BROTLI=ON"
    "-DCURL_DISABLE_LDAP=ON"
    "-DCURL_USE_LIBPSL=OFF"
    "-DCURL_USE_LIBSSH2=OFF"
    "-DUSE_LIBIDN2=OFF"
    "-DUSE_NGHTTP2=OFF"
  ];

  # The license texts of the code curl holds from elsewhere, which each file
  # begins with, beside its own.
  postInstall = ''
    mkdir -p "$out/share/licenses/curl"
    for file in inet_ntop.c inet_pton.c; do
      sed '/^#/,$d' "../lib/curlx/$file" > "$out/share/licenses/curl/LICENSE.$file"
    done
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    echo "a file of this build" > page
    "$prefix/bin/curl.exe" --version
    "$prefix/bin/curl.exe" --silent --show-error "file:///$PWD/page" | cmp - page
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://curl.se/";
    description = "Command line tool for transferring files with URL syntax";
    group = "Libraries";
    mainProgram = "curl";
  };
}
