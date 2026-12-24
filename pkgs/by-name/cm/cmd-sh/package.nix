# cmd-sh runs the part of cmd.exe's language that Perl's makefiles for Windows,
# and commands a Perl script gives system, are written in (cmd-sh.c says which),
# so a build of them starts no cmd.exe, a program from outside the store.
#
#   make SHELL=.../cmd-sh.exe .SHELLFLAGS=/c      for such a makefile
#   PERL5SHELL=".../cmd-sh.exe /x/d/c"            for perl
#
# Without that flag make runs a command it finds simple itself, and there is no
# program copy or rem.
{ stdenv }:
stdenv.mkDerivation {
  pname = "cmd-sh";
  version = "1.0";
  src = ./cmd-sh.c;
  dontUnpack = true;
  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    gcc -O2 -Wall -Wextra -Werror "$src" -o cmd-sh.exe
    runHook postBuild
  '';

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    bash "${./check.sh}" "$PWD/cmd-sh.exe"
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$prefix/bin"
    cp cmd-sh.exe "$prefix/bin"
    runHook postInstall
  '';

  meta = {
    description = "Small shell for makefiles and commands written for cmd.exe";
    group = "Build tools";
    mainProgram = "cmd-sh";
  };
}
