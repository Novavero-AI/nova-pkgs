# The DLLs the stdenv's fixup has a program import by their store paths, as
# the Stdenv (Windows) CI jobs build and run them (import-paths.sh).  Each
# check forbids substitutes, as the checks kaem builds do (see check.nix), so
# the stdenv builds it on every run.
#
# program imports left.dll, which its package installs under lib, and
# right.dll, at load time and delay-loaded.  Each of the two imports an
# answer.dll of its own, from two packages that give different answers, so a
# process holds two DLLs of one name.  It loads plugin.dll with LoadLibrary,
# which runtimeDlls names, and has a stripped copy of itself beside it, made
# after the fixup wrote the paths.
#
# after imports plugin.dll and has program, which holds a copy of it, as an
# input too.
#
# cases runs tests/stdenv-dll-paths-cases.sh, the fixup's cases over stand-ins
# for PE files, under the bash and the tools that run a build.
#
# linker has the linker reserve slots of the largest size, and refuse a link
# where two descriptors would share a slot.
let
  pkgs = import ../.. { };
  inherit (pkgs) stdenv;
  binutils = pkgs.binutils-native-x86_64;

  check =
    name: attrs:
    stdenv.mkDerivation (
      {
        name = "import-paths-${name}";
        src = ./import-paths;
        dontConfigure = true;
        allowSubstitutes = false;
        DLLTOOL = "${binutils}/bin/dlltool.exe";
      }
      // attrs
    );

  # A DLL in the directory DIR of its package, linked by COMMANDS, and its
  # import library.
  library =
    name: dir: attrs:
    check name (
      {
        installPhase = ''
          mkdir -p "$prefix/${dir}" "$prefix/lib"
          cp *.dll "$prefix/${dir}"
          cp *.a "$prefix/lib"
        '';
      }
      // attrs
    );

  answer =
    word:
    library "answer-${word}" "bin" {
      buildPhase = ''
        gcc -shared -o answer.dll answer.c -DANSWER='"${word}"' -Wl,--out-implib,libanswer.dll.a
      '';
    };

  left = library "left" "lib" {
    buildInputs = [ (answer "one") ];
    buildPhase = "gcc -shared -o left.dll left.c $LDFLAGS -lanswer -Wl,--out-implib,libleft.dll.a";
  };

  right = library "right" "bin" {
    buildInputs = [ (answer "two") ];
    buildPhase = ''
      gcc -shared -o right.dll right.c $LDFLAGS -lanswer
      "$DLLTOOL" --input-def right-now.def --output-lib libright-now.a
      "$DLLTOOL" --input-def right-later.def --output-delaylib libright-later.a
    '';
  };

  plugin = library "plugin" "bin" {
    buildPhase = "gcc -shared -o plugin.dll plugin.c -Wl,--out-implib,libplugin.dll.a";
  };

  # The build runs the program before the fixup, which finds its DLLs on
  # PATH: left.dll, which is under lib, only where the build says so.
  program = check "program" {
    buildInputs = [
      left
      right
      plugin
    ];
    runtimeDlls = "plugin.dll";
    buildPhase = "gcc -o import-paths.exe main.c $LDFLAGS -lleft -lright-now -lright-later";
    doCheck = true;
    checkPhase = ''
      cp "${left}/lib/left.dll" .
      ./import-paths.exe
    '';
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp import-paths.exe "$prefix/bin"
    '';
    postFixup = ''
      cp "$prefix/bin/import-paths.exe" "$prefix/bin/stripped.exe"
      "$STRIP" --strip-all "$prefix/bin/stripped.exe"
    '';
  };
in
{
  inherit program;

  after = check "after" {
    buildInputs = [
      program
      plugin
    ];
    buildPhase = "gcc -o after.exe after.c $LDFLAGS -lplugin";
    installPhase = ''
      mkdir -p "$prefix/bin"
      cp after.exe "$prefix/bin"
    '';
  };

  cases = check "cases" {
    buildPhase = ''
      bash "${../stdenv-dll-paths-cases.sh}" "${../../pkgs/stdenv/windows/setup-hooks}" > cases.txt || {
        cat cases.txt
        exit 1
      }
    '';
    installPhase = ''cp cases.txt "$out"'';
  };

  linker = check "linker" {
    buildPhase = "bash ./linker.sh";
    installPhase = ''cp linker.txt "$out"'';
  };
}
