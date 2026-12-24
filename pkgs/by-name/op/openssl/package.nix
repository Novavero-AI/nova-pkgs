# OpenSSL 3.5, the long-term support series: openssl.exe, and libcrypto and
# libssl as DLLs with import libraries and as static ones, for its target mingw64.
#
# Its configure script and much of its build are Perl.  That target is for a perl
# that writes paths with forward slashes; perl/File/Spec/Win32.pm has the set's
# perl, a program of Windows, write them so.
#
# OpenSSL looks for its configuration and certificates in etc/ssl, and for its
# providers in lib/ossl-modules, beside the bin it is in (windows-dirs.patch): for
# the DLLs of this package that is $out, and for a program handed out with a copy
# of them, or with OpenSSL linked in, the directory above the program's own bin.  A
# program that is not in a bin has its providers beside it, and no configuration or
# certificates but those that it or the environment names (OPENSSL_CONF).
#
# $out/etc/ssl has no certificates, so a program names those it trusts, by
# SSL_CERT_FILE or itself.  Windows' own are the store org.openssl.winstore:,
# which openssl.exe takes by -CAstore.
#
# OpenSSL's own test suite takes many times as long as its build, which leaves it
# out.  A change to this package or to perl is the time to run it:
#
#   nova-nix build . -A openssl.tests.suite
{
  stdenv,
  fetchurl,
  perl,
}:
let
  version = "3.5.10";

  openssl = stdenv.mkDerivation {
    pname = "openssl";
    inherit version;

    src = fetchurl {
      url = "https://github.com/openssl/openssl/releases/download/openssl-${version}/openssl-${version}.tar.gz";
      sha256 = "809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03";
    };

    nativeBuildInputs = [ perl ];

    # OpenSSL as released has the paths of those directories compiled in.  On a
    # machine without this store any user can make them, and an openssl.cnf there
    # loads a DLL into the program.
    patches = [ ./windows-dirs.patch ];

    # The scripts that write the assembly ask the compiler and the assembler for
    # their versions, with /dev/null for the input and the output, and leave out the
    # code for AVX and later where they get no answer.  gcc refuses one name for
    # both.
    postPatch = ''
      find crypto -name '*.pl' -exec grep -l /dev/null {} + | while IFS= read -r script; do
        sed -i 's|-o /dev/null|-o nul|g; s|/dev/null|NUL|g' "$script"
      done
    '';

    # PERL is the perl the makefile names, and HASHBANGPERL the one the installed
    # scripts name, which would keep this one in the store with OpenSSL.
    configureScript = "perl ./Configure";
    configureFlags = [
      "mingw64"
      "shared"
      "no-docs"
      "no-tests"
      "--libdir=lib"
      "enable-ec_nistp_64_gcc_128" # faster code for P-384 and P-521
    ];
    preConfigure = ''
      modules="${./perl}"
      export PERL5LIB="''${modules//\\//}"
      export PERL="$(type -P perl)" HASHBANGPERL="/usr/bin/env perl" RC="$WINDRES"
      configureFlagsArray+=("--openssldir=$prefix/etc/ssl")
    '';
    enableParallelBuilding = true;

    installTargets = [
      "install_sw"
      "install_ssldirs"
    ];

    # Without the code for AVX and later, which nothing else here would notice,
    # OpenSSL is only slower.  The certificate takes the installed openssl.cnf, and
    # the legacy provider the directory of the modules.
    #
    # directories.c prints the directories OpenSSL looks in.  A program with a copy of
    # the DLL beside it, or with OpenSSL linked in, gets its own, and no library holds
    # the path of this package.
    #
    # copy_out makes such a program of the build's openssl.exe: the installed one
    # names the DLLs of this package by their paths.
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      if ! grep -q vaesenc crypto/modes/aes-gcm-avx512.s; then
        echo "openssl: the assembly has no code for AVX-512" >&2
        exit 1
      fi
      built=$PWD
      cd "$NIX_BUILD_TOP"
      "$prefix/bin/openssl" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
        -keyout key.pem -out certificate.pem -subj /CN=check
      "$prefix/bin/openssl" verify -CAfile certificate.pem certificate.pem
      "$prefix/bin/openssl" list -providers -provider legacy

      if grep -F "''${prefix##*[/\\]}" "$prefix"/bin/libcrypto*.dll "$prefix"/lib/lib{crypto,ssl}.a
      then exit 1; fi
      copy_out() {
        mkdir -p "$1"
        cp "$prefix"/bin/libcrypto*.dll \
          "$built"/{libssl*.dll,apps/openssl.exe,providers/legacy.dll} "$1"
      }
      copy_out own
      mkdir -p program/bin
      gcc "${./directories.c}" -I"$prefix/include" -L"$prefix/lib" -lcrypto -o own/shared.exe
      gcc "${./directories.c}" -I"$prefix/include" "$prefix/lib/libcrypto.a" \
        -lws2_32 -lgdi32 -lcrypt32 -o own/static.exe
      cp own/static.exe program/bin

      # looks_in PROGRAM DIRECTORY...: those for the configuration, providers and engines
      looks_in() {
        got=$("$1" | tr -d '\r' | tr '\\' /)
        [ "$got" = "$(printf '%s\n' "''${@:2}")" ] || { echo "openssl: $1 looks in $got" >&2; exit 1; }
      }
      top=''${NIX_BUILD_TOP//\\//}
      looks_in own/shared.exe none "$top/own" "$top/own"
      looks_in own/static.exe none "$top/own" "$top/own"
      looks_in program/bin/static.exe "$top"/program/{etc/ssl,lib/ossl-modules,lib/engines-3}

      # An openssl.cnf beside the program is not read, though it says what would be seen.
      printf '%s\n' 'openssl_conf = all' '[all]' 'providers = names' \
        '[names]' 'legacy = settings' '[settings]' 'activate = 1' > own/openssl.cnf
      OPENSSL_CONF=own/openssl.cnf own/openssl list -providers | grep legacy
      if own/openssl list -providers | grep legacy; then
        echo "openssl: the program reads the openssl.cnf beside it" >&2
        exit 1
      fi

      # In a bin this far down the path of the providers is too long for OpenSSL, which
      # then loads none, and not the one that Windows finds in the current directory.
      deep=$(printf '%*s' $((229 - ''${#top})) "")
      deep=$top/''${deep// /d}
      copy_out "$deep/bin"
      OPENSSL_MODULES="$top/own" "$deep/bin/openssl" list -providers -provider legacy
      mkdir planted
      cp "$built/providers/legacy.dll" planted/legacy.dll.dll
      cd planted
      if got=$("$deep/bin/openssl" list -providers -provider legacy 2>&1) ||
        ! grep 'no directory of modules' <<< "$got"; then
        printf 'openssl: %s\n' "with no directory for the providers it says:" "$got" >&2
        exit 1
      fi
      runHook postInstallCheck
    '';

    passthru.tests.suite = openssl.overrideAttrs (old: {
      configureFlags = builtins.filter (flag: flag != "no-tests") old.configureFlags;
      doCheck = true;
      checkTarget = "test";
      preCheck = ''
        export HARNESS_JOBS=$NIX_BUILD_CORES
      '';
    });

    meta = {
      homepage = "https://www.openssl.org/";
      description = "Cryptographic library that implements the SSL and TLS protocols";
      group = "Libraries";
      mainProgram = "openssl";
    };
  };
in
openssl
