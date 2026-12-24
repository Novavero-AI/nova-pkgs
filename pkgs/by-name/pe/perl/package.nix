# Perl, built with its own makefile for Windows and gcc, and the setup hook a
# package that takes it as a build input builds with (setup-hook.sh):
#
#   { stdenv, perl }:
#   stdenv.mkDerivation { name = "foo"; src = ...; nativeBuildInputs = [ perl ]; }
#
# That makefile, and those Perl's MakeMaker writes for the modules, are in the
# language of cmd.exe, a program from outside the store.  cmd-sh runs the part of
# it they use: make takes it as SHELL and perl as PERL5SHELL, so nothing here
# starts cmd.exe.
#
# perl.exe reads nothing from the registry (USE_NO_REGISTRY), which is the
# machine's and not the build's inputs'.
#
# $Config names no directory of the compiler, which perl would keep in the store
# with it, several times its own size.  makemaker-gcc-libraries.patch has
# MakeMaker ask gcc for the directories of the libraries a module links instead.
#
# Perl's own test suite takes several times as long as its build, which leaves it
# out.  A change to this package or to cmd-sh is the time to run it:
#
#   nova-nix build . -A perl.tests.suite
{
  stdenv,
  fetchurl,
  cmd-sh,
}:
let
  version = "5.44.0";

  # The files of the suite that cannot pass here.  A failure in any other fails
  # it.
  skippedTests = [
    # Looks for the two files postPatch removes.
    "porting/manifest.t"

    # Read what cmd.exe's dir and set print, which cmd-sh does not have.
    "op/glob.t"
    "op/magic.t"

    # Run batch files, which Windows starts cmd.exe for.
    "win32/system.t"
    "ExtUtils-PL2Bat/t/make_executable.t"
    "Test-Harness/t/source_handler.t"

    # Has perl -T start programs, which it refuses to do while PERL5SHELL comes
    # from the environment.
    "op/taint.t"

    # Runs attrib, a program of Windows' that is not on PATH.
    "Win32API-File/t/file.t"
  ];

  perl = stdenv.mkDerivation {
    pname = "perl";
    inherit version;

    src = fetchurl {
      url = "https://www.cpan.org/src/5.0/perl-${version}.tar.gz";
      sha256 = "3b855066b92491cb40e86affb1ca57d1a388aa43e51b91c7806a32c2f65f96c3";
    };

    # The shell of the build, and of the setup hook, which names it @cmdSh@.
    cmdSh = "${cmd-sh}/bin/cmd-sh.exe";
    setupHook = ./setup-hook.sh;

    # makemaker-cmd-sh.patch: MakeMaker names COMSPEC, cmd.exe's path, as the shell of
    # the makefiles it writes.  Where PERL5SHELL is cmd-sh, they name that and its
    # flags.  COMSPEC stays as it is, since programs other than perl take it for
    # cmd.exe, CMake among them.
    #
    # win32-child-std-handles.patch: perl gives a child it starts after closing STDERR
    # the number of a handle that the child does not have, with which the child
    # does not start in a sandboxed build.  MakeMaker's search for perl does so.
    #
    # win32-parallel-build.patch: the jobs that build the modules load some of them
    # from lib, and fail on one that another job has only half written there.  They
    # wait for that job.
    patches = [
      ./makemaker-cmd-sh.patch
      ./makemaker-gcc-libraries.patch
      ./win32-child-std-handles.patch
      ./win32-parallel-build.patch
    ];

    # The two files are a DLL as text, for Sys::Syslog on Windows, a module
    # Perl's build for Windows leaves out.
    #
    # SHELL is cmd-sh's, given to make below, which the makefile's own would hide.
    # The compiler's version, printed and not used, is taken apart with a loop
    # cmd-sh does not know, and stays empty.  The %% is for the batch file that make
    # writes for cmd.exe, where it stands for one.  Perl's other makefile for Windows
    # makes streamzip.bat too, which this one leaves out.
    #
    # The scripts that make the programs in bin, Unicode's tables and the list of what
    # perl544.dll exports (makedef.pl) run beside those jobs and wait for none.  The
    # modules they load come from their sources before lib, as Perl has it on every
    # system but Windows.
    #
    # The time of the configuration, which perl -V prints, is the source's and not
    # the build's.  perl544.dll is linked with the file that lists what it exports,
    # as the modules' DLLs are, and not with the table dlltool makes of it, in which
    # dlltool puts the time.
    postPatch = ''
      rm cpan/Sys-Syslog/win32/PerlLog_dll.uu cpan/Sys-Syslog/win32/PerlLog_RES.uu
      substituteInPlace win32/GNUmakefile \
        --replace-fail 'SHELL := cmd.exe' "" \
        --replace-fail '$(shell for /f "delims=. tokens=1,2,3"' '$(shell rem' \
        --replace-fail '"%%.*g"' '"%.*g"' \
        --replace-fail '..\utils\zipdetails' '..\utils\zipdetails ..\utils\streamzip' \
        --replace-fail ' -L"$(subst ;," -L",$(CCLIBDIR))"' "" \
        --replace-fail 'Extensions_static) $(LIBFILES) $(PERLEXPLIB)' \
          'Extensions_static) $(LIBFILES) perldll.def'
      substituteInPlace write_buildcustomize.pl \
        --replace-fail "\$^O eq 'MSWin32' ? ('lib', @toolchain ) : (@toolchain, 'lib')" \
          "@toolchain, 'lib'"
      substituteInPlace win32/config_sh.PL \
        --replace-fail 'scalar localtime' 'scalar gmtime($ENV{SOURCE_DATE_EPOCH})'
    '';

    # Configure is Perl's for Unix.
    dontConfigure = true;

    # CCINCDIR and CCLIBDIR are the compiler's directories, for $Config, and
    # TESTPREPGCC copies its DLLs, which nothing here needs, beside the tests'
    # perl.  perl -V prints the user and the address.
    preBuild = ''
      cd win32
      cmdSh=''${cmdSh//\\//}
      export PERL5SHELL="$cmdSh /x/d/c" USERNAME=nobody
      makeFlagsArray+=(
        "SHELL=$cmdSh"
        ".SHELLFLAGS=/c"
        "INST_TOP=''${prefix//\//\\}"
        "CCINCDIR="
        "CCLIBDIR="
        "TESTPREPGCC="
        "USE_NO_REGISTRY=define"
        "EMAIL=nobody@example.invalid"
        "PLMAKE=make"
      )
    '';
    enableParallelBuilding = true;

    # miniperl, which makes files of the build, has its own configuration.
    postBuild = ''
      number=$(../miniperl.exe -e 'print 1.5')
      [ "$number" = 1.5 ] || { echo "miniperl prints 1.5 as $number" >&2; exit 1; }
    '';

    installTargets = [ "installbare" ];

    # Two programs are installed as second names of a file (hard links), which a
    # nova-nix service may refuse in an output, so each becomes a file of its own.
    #
    # The licenses are perl's other one and those of what it holds from elsewhere.
    postInstall = ''
      find "$prefix" -type f -links +1 -exec sh -c \
        'cp -p "$1" "$1.copy" && mv -f "$1.copy" "$1"' sh {} \;

      licenses="$prefix/share/licenses/perl"
      mkdir -p "$licenses"
      cp ../Artistic "$licenses"
      cp ../cpan/Compress-Raw-Bzip2/bzip2-src/LICENSE "$licenses/LICENSE.bzip2"
      sed '/^\*\//q' ../cpan/Compress-Raw-Zlib/zlib-src/zlib.h > "$licenses/LICENSE.zlib"
      sed '/^\*\//q' ../time64.c > "$licenses/LICENSE.time64"
      notice='/^ \* Copyright/,/^ \*\//p'
      sed -n "$notice" ../dist/PathTools/Cwd.xs > "$licenses/LICENSE.realpath"
      sed -n "$notice" ../cpan/Time-Piece/Piece.xs > "$licenses/LICENSE.strptime"
    '';

    # The installed perl builds a module, as a package that takes perl does, and runs
    # its tests, which use the modules with C code that come with perl
    # (check/t/check.t).  The hook leaves COMSPEC alone, and nothing starts what it
    # names, which is not there.
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      if find "$prefix" -type f -links +1 | grep .; then exit 1; fi
      for library in realpath strptime time64 zlib; do
        grep -i copyright "$prefix/share/licenses/perl/LICENSE.$library"
      done

      unset PERL5SHELL
      export COMSPEC='C:\none\cmd.exe'
      source "$prefix/nix-support/setup-hook"
      [ "$COMSPEC" = 'C:\none\cmd.exe' ]
      cp -r "${./check}" "$NIX_BUILD_TOP/check"
      chmod -R u+w "$NIX_BUILD_TOP/check"
      cd "$NIX_BUILD_TOP/check"
      PATH="$prefix/bin:$PATH"
      perl Makefile.PL
      if grep -i system32 Makefile; then exit 1; fi
      make
      make test
      runHook postInstallCheck
    '';

    # A test of MakeMaker's writes a makefile with COMSPEC as its shell.
    #
    # PERL_SKIP_TTY_TEST leaves out the one test of op/stat.t that needs a
    # terminal.  The factor is for the tests that give themselves some seconds, which
    # are too few on a machine that is busy with other builds too.
    passthru.tests.suite = perl.overrideAttrs (_: {
      doCheck = true;
      checkTarget = "test";
      preCheck = ''
        export COMSPEC=$cmdSh PERL_SKIP_TTY_TEST=1 PERL_TEST_TIME_OUT_FACTOR=10
        export TEST_JOBS=$NIX_BUILD_CORES
        checkFlagsArray+=("TEST_SWITCHES=-nre ${toString skippedTests}")
      '';
    });

    meta = {
      homepage = "https://www.perl.org/";
      description = "Standard implementation of the Perl 5 programming language";
      group = "Build tools";
      mainProgram = "perl";
    };
  };
in
perl
