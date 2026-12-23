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
# need Perl, which is not either, so the check after the install runs the
# program it installed.
#
# LDAP is off, as nixpkgs has it by default.  It is Windows' wldap32.dll, which
# the stdenv's list of Windows' DLLs (bundle-dlls.sh) does not name, so the
# fixup would refuse libcurl.dll, and any program that imports it.
{
  nuStdenv,
  fetchurl,
  cmake,
  pkg-config,
  brotli,
  zlib,
}:
let
  version = "8.24.0";
in
nuStdenv.mkDerivation {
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

  configurePhase.flags = [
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

  doInstallCheck = true;
  installCheckPhase = ''
    "a file of this build" | save page
    ^($env.out)/bin/curl.exe --version
    let url = $"file:///($env.PWD | str replace --all '\' '/')/page"
    let read = ^($env.out)/bin/curl.exe --silent --show-error $url
    if $read != "a file of this build" {
      error make --unspanned { msg: $"curl read '($read)' from ($url)" }
    }
  '';

  meta = {
    homepage = "https://curl.se/";
    description = "Command line tool for transferring files with URL syntax";
    mainProgram = "curl";
  };
}
