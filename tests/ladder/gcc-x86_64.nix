# The package set's gcc-x86_64, as the GCC 16 x86_64 (Windows) CI jobs build
# it.  Each check has busybox's sh run a script that writes lines to its
# output, without the carriage returns the C library's text-mode files end a
# line with, which CI compares with the file of this directory named for it.
# A step that fails leaves its lines out.
#
# hello-c has the C driver compile hello.c and link it, with no flag
# naming a directory, into a program that runs, and writes the
# configuration gcc -v prints, in brackets, and its thread model.  The
# program is tests/ladder/gcc-latest.nix's, for x86_64: it prints the
# compiler's version and default C standard, the release of the MinGW-w64
# headers the compiler reads and the C library's version, C23's constexpr,
# nullptr, bool, typeof and an enumeration with a fixed underlying type,
# the sizes of a pointer, a long, a long long and a long double, which
# x86_64 Windows makes 8, 4, 8 and 16 bytes, a 128-bit division and
# remainder of values read at run time, which libgcc's __divmodti4
# computes, and a product of two unsigned _BitInt(256) values, which
# libgcc's __mulbitint3 computes.
#
# hello-cxx has the C++ driver compile tests/ladder/gcc-latest.nix's hello.cc
# and link it the same way: the compiler, libstdc++, libsupc++ and libgcc's
# unwinder working together through C++20, GCC 16's default, with four
# std::jthread threads under the win32 thread model and two exceptions,
# one unwound through four frames, which on x86_64 unwind through SEH.
#
# Each script writes what its program prints and its exit status, the
# DLLs the program imports, which are kernel32.dll and the UCRT's API sets
# alone since libgcc and libstdc++ are static, functions of libgcc's (and for
# C++ libsupc++'s and libstdc++'s) in its symbol table, each with no
# underscore before it, how many CodeView entries its debug directory
# holds, which is none with no build ID, how many debugging sections it
# has, which is none, and the machine and optional header magic of its PE
# header, which od reads from the file and not binutils.  nm sorts by the
# collation of Windows' own locale (see tests/ladder/gcc46.nix), so it lists
# them unsorted and busybox's sort, which compares bytes, sorts them.  The
# answer files are derived, not recorded: the programs' lines are what the
# C and C++ standards, GCC's documented predefined macros, the x86_64
# Windows ABI and MinGW-w64's headers define them to print, the gcc -v
# lines are what the driver prints for the configuration the build phase
# leaves empty and the target's thread model, the DLLs, symbols, entries and
# sections follow from the configuration, and 0x8664 and 0x20b are the PE
# format's IMAGE_FILE_MACHINE_AMD64 and PE32+.
#
# stamps lists every program and DLL gcc-x86_64 installs with the
# TimeDateStamp of its COFF file header, as tests/ladder/gcc-latest.nix's
# stamps does, and CI compares the lines with
# tests/ladder/gcc-x86_64-stamps-answer.txt, which lists the programs the
# build installs, each with 0.
let
  inherit (import ../.. { })
    stage0-pe32
    busybox-w32
    binutils-x86_64
    gcc-x86_64
    ;
  inherit (stage0-pe32) writeText;
  kaem = import ./check.nix stage0-pe32.kaem;

  peHeader = import ../lib/pe-header.nix;

  # The programs hello-c and hello-cxx compile.  Each file ends in a newline,
  # so the EOF after it is on a line of its own.
  helloC = builtins.readFile ../lib/hello-c23-x86_64.c;
  helloCxx = builtins.readFile ../lib/hello-cxx20.cc;

  helloCScript = writeText "hello-c.sh" ''
    out=$1
    gcc=$2/bin/x86_64-w64-mingw32-gcc.exe
    prefix=$3/bin/x86_64-w64-mingw32-
    ${peHeader}
    cat > hello.c <<'EOF'
    ${helloC}EOF
    "$gcc" -O2 -o hello.exe hello.c
    status=0
    ./hello.exe > run.txt || status=$?
    {
      cat run.txt
      echo "hello.exe exits $status"
      echo "configured with: [$("$gcc" -v 2>&1 | tr -d '\r' | sed -n 's/^Configured with: //p')]"
      "$gcc" -v 2>&1 | tr -d '\r' | grep "^Thread model:"
      "''${prefix}objdump.exe" -p hello.exe | grep "DLL Name"
      "''${prefix}nm.exe" -p hello.exe | tr -d '\r' | grep -e " T __divmodti4$" -e " T __mulbitint3$" | cut -d " " -f 2- | sort
      echo "CodeView entries: $("''${prefix}objdump.exe" -p hello.exe | grep -c "(format RSDS")"
      echo "debugging sections: $("''${prefix}objdump.exe" -h hello.exe | grep -c " \.debug_")"
      pe_header hello.exe
    } | tr -d '\r' > "$out"
  '';

  helloCxxScript = writeText "hello-cxx.sh" ''
    out=$1
    gxx=$2/bin/x86_64-w64-mingw32-g++.exe
    prefix=$3/bin/x86_64-w64-mingw32-
    ${peHeader}
    cat > hello.cc <<'EOF'
    ${helloCxx}EOF
    "$gxx" -O2 -o hello.exe hello.cc
    status=0
    ./hello.exe > run.txt || status=$?
    {
      cat run.txt
      echo "hello.exe exits $status"
      "''${prefix}objdump.exe" -p hello.exe | grep "DLL Name"
      "''${prefix}nm.exe" -p hello.exe | tr -d '\r' | grep -e " T __cxa_throw$" -e " T __gxx_personality_seh0$" -e " T _Unwind_RaiseException$" -e " T _ZNSt6thread15_M_start_threadESt10unique_ptrINS_6_StateESt14default_deleteIS1_EEPFvvE$" | cut -d " " -f 2- | sort
      echo "CodeView entries: $("''${prefix}objdump.exe" -p hello.exe | grep -c "(format RSDS")"
      echo "debugging sections: $("''${prefix}objdump.exe" -h hello.exe | grep -c " \.debug_")"
      pe_header hello.exe
    } | tr -d '\r' > "$out"
  '';

  stampsScript = import ../lib/stamps.nix writeText;
in
{
  hello-c = kaem.runCommand "gcc-x86_64-hello-c" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${helloCScript} ''${out} ${gcc-x86_64} ${binutils-x86_64}
  '';

  hello-cxx = kaem.runCommand "gcc-x86_64-hello-cxx" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${helloCxxScript} ''${out} ${gcc-x86_64} ${binutils-x86_64}
  '';

  stamps = kaem.runCommand "gcc-x86_64-stamps" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${stampsScript} ''${out} ${gcc-x86_64}
  '';
}
