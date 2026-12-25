# CPython, built with its configure script and make as MSYS2 builds it with gcc,
# against msvcrt.dll:
#
#   { stdenv, python3 }:
#   stdenv.mkDerivation { name = "foo"; src = ...; nativeBuildInputs = [ python3 ]; }
#
# CPython's own build for Windows needs Visual C++.  mingw.patch is what MSYS2
# changes in this release for gcc, and configure.patch what autoconf then makes of
# configure.ac.  Such a Python has the directories of one on Unix, bin and
# lib/python3.14, and sys.platform is win32.  Its modules in C end in
# .cp314-mingw_x86_64_msvcrt_gnu.pyd, or .pyd, and it loads none that are made for
# python.org's.
#
# It finds its library from the directory python3.exe is in, and reads nothing of
# the registry to start.
#
# A script may find these different from python.org's Python for Windows:
#
# - strftime raises ValueError for a directive that msvcrt.dll does not have, which
#   is each one newer than C89, such as %F and %T, and for the %y of a year before
#   1900.  time.strftime does so for %z too, which datetime's strftime has.
# - math.fma, powers, sines and cosines are mingw-w64's, and can be off in the last
#   places.  The sine and cosine of a huge number are far off.
#
# As there, mimetypes and urllib's search for a proxy read the registry when they are
# called, and ssl.create_default_context() trusts Windows' own certificate stores.
#
# The build needs no Python: it makes one with no modules in C first
# (_bootstrap_python), which writes the frozen modules for the one it installs.
#
# Left out are pip, tkinter, IDLE and turtle, and the modules whose libraries are not
# in the set: bz2, lzma, compression.zstd, sqlite3, dbm.gnu, dbm.ndbm, curses and
# readline.  zoneinfo has no data of its own, and takes the tzdata package.
#
# Python's own tests are not installed.  A second build has them, and runs them.  A
# change to this package, or to libffi or openssl, is the time for it:
#
#   nova-nix build . -A python3.tests.suite
{
  stdenv,
  fetchurl,
  pkg-config,
  libffi,
  openssl,
  zlib,
}:
let
  version = "3.14.11";

  # The files of the suite that cannot run here, and the tests of the others that
  # cannot pass.  A failure of any other fails it.
  skippedFiles = [
    # Need ensurepip, or an environment with pip in it.  check/check.py makes one
    # without.
    "test_cext"
    "test_ensurepip"
    "test_venv"
  ];
  skippedTests = [
    # Ask for directives that msvcrt.dll's strftime does not have, among them %C, %F,
    # %G, %u and %V, or for the %y of a year before 1900.  Each is a ValueError.
    "*.test_strftime_y2k"
    "*.test_strftime_y2k_c99"
    "*.TestTime*.test_strftime_special"
    "test.test_strftime.Y1900Tests.test_y_before_1900"
    "test.test_strptime.CalculationTests.test_week_of_year_and_day_of_week_calculation"
    "test.test_strptime.StrptimeTests.test_weekday"
    "test.test_strptime.TimeRETests.test_compile"

    # Its setlocale takes no encoding by a long name.
    "test.test_locale.TestRealLocales.test_setlocale_long_encoding"

    # mingw-w64's fma rounds more than once, so its last digit is often another, and
    # overflows where the sum would not.  Its acosh is less exact near 1 than the
    # tests ask, and its erfc says that the answer for a large negative number, 2, is
    # too large.
    "test.test_math.FMATests.test_fma_infinities"
    "test.test_math.FMATests.test_fma_overflow"
    "test.test_math.FMATests.test_fma_zero_result"
    "test.test_math.FMATests.test_random"
    "test.test_math.MathTests.test_mtestfile"
    "test.test_math.MathTests.test_testfile"

    # Expect the slashes, or the directories, of python.org's Python for Windows.
    # The two on links name the program's own directory as PYTHONHOME.
    "test.test_cmd_line.CmdLineTest.test_dump_path_config"
    "test.test_platform.PlatformTest.test_architecture_via_symlink"
    "test.test_site.CommandLineTests.test_no_args"
    "test.test_site.HelperFunctionsTests.test_getsitepackages"
    "test.test_sysconfig.TestSysConfig.test_symlink"

    # Puts a file beside a copy of the DLL, where the copied program would look if it
    # did not take the DLL of the store.
    "test.test_site._pthFileTests.test_underpth_dll_file"

    # A build has TZ set, which time.tzname does not follow, and no ProgramFiles, which
    # the other two take a path from.
    "test.test_time.TestPytime.test_localtime_timezone"
    "test.test_winapi.WinAPITests.test_getlongpathname"
    "test.test_winapi.WinAPITests.test_getshortpathname"

    # A module sees its own jump to a function of the DLL as the function's address,
    # since the headers do not say that it is imported.  The tests of PEP 523 give
    # Python its own evaluator back by that address, which Python takes for another.
    "test.test_capi.test_object.CAPITest.test_is_unique_temporary"

    # Looks for the wheel postPatch removes.
    "test.test_tools.test_makefile.TestMakefile.test_makefile_test_folders"

    # Moves the module of sqlite3, which is left out.
    "test.test_import.ImportTests.test_dll_dependency_import"
  ];

  python3 = stdenv.mkDerivation {
    pname = "python3";
    inherit version;

    src = fetchurl {
      url = "https://www.python.org/ftp/python/${version}/Python-${version}.tar.xz";
      sha256 = "700b6544c39dab58dcde2d9358e77a3408995aa1bf9fa6eb51105432fe4e6335";
    };

    nativeBuildInputs = [ pkg-config ];
    buildInputs = [
      libffi
      openssl
      zlib
    ];

    # exe-targets.patch: make looks for the programs that build others by their names
    # without .exe, finds none, and would build them, and all that follows from them,
    # again to install.
    #
    # no-msystem.patch: MSYS2's Python has / for os.sep where MSYSTEM is set, as
    # Git for Windows' bash sets it.  This one has \ wherever it is started from.
    #
    # strftime.patch: msvcrt.dll's strftime gives no text at all for a format with a
    # directive it does not have, and the name of the time zone for %z.  Both are an
    # error, as an unknown directive is where Visual C++ builds Python.
    patches = [
      ./mingw.patch
      ./configure.patch
      ./exe-targets.patch
      ./no-msystem.patch
      ./strftime.patch
    ];

    # pip and the tests' setuptools are wheels, with ready-made programs in them.
    #
    # configure runs MSYS2's pwd -W for a path of Windows', which this bash's pwd
    # prints, and takes the carriage return gcc ends its answer with for a name.
    #
    # configure works out the version in the DLL from the 0xF of patchlevel.h, which
    # busybox's awk reads as 0.
    #
    # venv copies its programs with their attributes, and Windows deletes none that is
    # read-only, as every file of the store is.
    #
    # The makefile quotes for a windres that starts the preprocessor through a shell,
    # which the stdenv's does not.  Links become copies, since Windows lets few
    # users make one.
    postPatch = ''
      rm -r Lib/{ensurepip,idlelib,test/wheeldata,tkinter,turtledemo,turtle.py}
      substituteInPlace configure \
        --replace-fail 'pwd -W' pwd \
        --replace-fail '--print-multiarch 2>/dev/null' '--print-multiarch 2>/dev/null | tr -d "\r"' \
        --replace-fail 'levels[$2]=$3' 'levels[$2]=index("0123456789ABCDEF", substr($3, 3)) - 1'
      substituteInPlace Lib/venv/__init__.py \
        --replace-fail 'shutil.copy2(src, dest)' 'shutil.copyfile(src, dest)'
      substituteInPlace Makefile.pre.in \
        --replace-fail '\\\"' '\"' \
        --replace-fail '$(LN) -s ' 'cp ' \
        --replace-fail '$(LN) -sf ../../$$mod' 'cp $$mod'
    '';

    configureFlags = [
      "--enable-shared"
      "--without-ensurepip"
      "--with-tzpath=" # the default is /usr/share/zoneinfo and others like it
      "--disable-test-modules"
    ];

    # configure takes the name of the system from uname, which is busybox's here.
    #
    # sysconfig keeps the commands of the build for those of other modules, so they
    # are named without their paths.  OPT is configure's own without -g.  configure
    # writes the path of the prefix down only if it is there.
    preConfigure = ''
      export MACHDEP=win32 ac_sys_system=MINGW ac_sys_release=
      export AR=ar INSTALL="install -c" MKDIR_P="mkdir -p"
      export OPT="-O3 -Wall" CFLAGS=
      mkdir -p "$prefix"
    '';
    enableParallelBuilding = true;

    # Each .pyc holds a hash of its source in place of the time, and Python does not
    # compare them, as nothing in the store changes.  One process compiles them all:
    # Windows lets none replace a .pyc that another reads, and the compiler's own
    # modules are among them.
    compileFlags = [ "--invalidation-mode" "unchecked-hash" ];
    preInstall = ''
      installFlagsArray+=("COMPILEALL_OPTS=-j1 $compileFlags")
    '';

    # What sysconfig says of this build names the inputs, which it would keep in the
    # store, and the build directory, with either slash.  A module that needs an input
    # names it itself.
    #
    # ld writes the time into an import library, which objcopy -D takes out.
    #
    # license.rst has the licenses of what Python holds from elsewhere, but for those
    # at the top of these files.
    postInstall = ''
      library="$prefix/lib/python3.14"
      buildTop=''${NIX_BUILD_TOP//[\/\\]/'[/\\]+'}
      sed -i -E \
        -e "s# ?-[IL]$NIX_STORE/[^ '\"]*##g" \
        -e "s#PKG_CONFIG_PATH=[^']*#PKG_CONFIG_PATH=#" \
        -e "s#$buildTop#/no-such-path#g" \
        "$library"/{_sysconfig*.py,_sysconfig*.json,config-*/Makefile}
      "$prefix/bin/python3" -m compileall -q -f -o 0 -o 1 -o 2 $compileFlags \
        "$library"/_sysconfigdata*.py
      for import in "$prefix"/lib/*.dll.a; do objcopy -D "$import"; done

      rm "$prefix"/bin/idle3*
      cp "$prefix/bin/python3.exe" "$prefix/bin/python.exe"

      licenses="$prefix/share/licenses/python3"
      mkdir -p "$licenses"
      cp Doc/license.rst "$licenses/LICENSE.incorporated.rst"
      for file in Modules/{_hacl/Hacl_HMAC,_localemodule,_winapi}.c Python/getopt.c; do
        sed '/\*\//q' "$file" > "$licenses/LICENSE.''${file##*/}"
        grep -i copyright "$licenses/LICENSE.''${file##*/}"
      done
    '';

    # check/check.py says what it looks at.  check/extension.c is a module that the
    # installed Python's own answers build.
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      cd "$NIX_BUILD_TOP"
      if find "$prefix" -type l | grep .; then exit 1; fi
      if grep -rlE "$buildTop|-(pkgconf|stdenv-windows-tools)" "$prefix"; then exit 1; fi

      mkdir modules
      suffix=$("$prefix/bin/python3" "$prefix/bin/python3-config" --extension-suffix | tr -d '\r')
      gcc -shared -o "modules/extension$suffix" "${./check/extension.c}" \
        $("$prefix/bin/python3" "$prefix/bin/python3-config" --includes | tr -d '\r') \
        -L"$prefix/lib" -lpython3.14
      PYTHONPATH=$PWD/modules MSYSTEM=MINGW64 "$prefix/bin/python3" "${./check/check.py}"
      runHook postInstallCheck
    '';

    passthru.tests.suite = python3.overrideAttrs (old: {
      configureFlags = builtins.filter (flag: flag != "--disable-test-modules") old.configureFlags;
      installCheckPhase = ''
        runHook preInstallCheck
        cd "$NIX_BUILD_TOP"
        "$prefix/bin/python3" -m test -j"$NIX_BUILD_CORES" --timeout 1200 \
          ${toString (map (test: "--ignore '${test}'") skippedTests)} \
          --exclude ${toString skippedFiles}
        runHook postInstallCheck
      '';
    });

    meta = {
      homepage = "https://www.python.org/";
      description = "Interpreter of the Python programming language";
      group = "Build tools";
      mainProgram = "python3";
    };
  };
in
python3
