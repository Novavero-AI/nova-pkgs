# The package set's gcc-native-x86_64, as the native x86_64 (Windows) CI jobs
# build it.  Each check has busybox's sh run a script that writes lines to
# its output, without the carriage returns the C library's text-mode files end
# a line with, which CI compares with the file of this directory named for
# it.  A step that fails leaves its lines out.
#
# hello-c and hello-cxx are tests/ladder/gcc-x86_64.nix's, which says what
# each program prints and why, with the drivers by their own names, gcc
# and g++, and binutils-native-x86_64's nm and objdump.  The compiler
# finds MinGW-w64's headers and runtime and binutils-native-x86_64's
# assembler and linker with no flag naming a directory and nothing on
# PATH.  Each writes what that check writes, which is the same, since the
# release, the configuration that shapes a program and the runtime are
# the same, and then what makes this compiler the native one.  hello-c
# writes how many lines of what the driver's -v prints name
# /usr/local/include, which a compiler whose host is its target searches
# unless no-local-include-dir.patch takes it out: none.  Each writes, for
# each of the driver and the compiler proper, gcc.exe and cc1.exe for C
# and g++.exe and cc1plus.exe for C++, the machine and optional header
# magic of its PE header, 0x8664 and 0x20b, an x86_64 PE32+ image, where
# gcc-x86_64's are i386 PE32; KERNEL32.dll and the UCRT's API set for a
# program's start, which every MinGW-w64 program imports, among the DLLs it
# imports, so that the count after them is known to read its import table;
# and how many of those DLLs are msvcrt.dll, GCC's runtime libraries,
# winpthreads or mcfgthreads, which is none, since gcc-x86_64, which links
# them, has the UCRT, static libraries and the win32 thread model.
#
# c-library has gcc compile gcc-native-x86_64/c-library.c, which asks the C
# library for what msvcrt.dll answers wrongly, and for two remainders that the
# x87's instructions get wrong on ARM64 Windows, and says of each answer whether
# it is right.  It then writes how many of those instructions the compiler puts
# into the same program with -ffast-math: none, as fmod-from-the-c-library.patch
# has it.
#
# dll-exit has g++ link gcc-native-x86_64/dll-exit.cc into a DLL that
# overwrites what it frees, and gcc link dll-exit.c, a program that calls it.
# The program exits with 0 where nothing in the DLL reads thread-local storage
# after the runtime has freed it.
#
# stamps lists every program and DLL gcc-native-x86_64 installs with the
# TimeDateStamp of its COFF file header, as tests/ladder/gcc-latest.nix's
# stamps does, and CI compares the lines with
# tests/ladder/gcc-native-x86_64-stamps-answer.txt, which lists the programs
# the build installs, each with 0: the drivers, cpp, gcov and its tools
# and gcc-ar, gcc-nm and gcc-ranlib by their own names, the drivers and
# the last three by the target's name too, and cc1, cc1plus, collect2,
# lto-wrapper and g++-mapper-server in libexec.
let
  inherit (import ../.. { })
    stage0-pe32
    busybox-w32
    binutils-native-x86_64
    gcc-native-x86_64
    ;
  inherit (stage0-pe32) writeText;
  kaem = import ./check.nix stage0-pe32.kaem;

  peHeader = import ../lib/pe-header.nix;

  # The programs hello-c and hello-cxx compile.  Each file ends in a newline,
  # so the EOF after it is on a line of its own.
  helloC = builtins.readFile ../lib/hello-c23-x86_64.c;
  helloCxx = builtins.readFile ../lib/hello-cxx20.cc;

  # For each of two programs of the compiler's, by their paths under its
  # output: its machine and optional header magic, the DLLs of Windows' own
  # every MinGW-w64 program imports among those it imports, and how many of
  # them are msvcrt.dll, GCC's runtime libraries, winpthreads or mcfgthreads.
  ownPrograms = ''
    own_programs() {
      for program in "$1" "$2"; do
        (cd "$compiler" && pe_header "$program")
        imports=$(cd "$compiler" && "''${prefix}objdump.exe" -p "$program" | tr -d '\r' | grep "DLL Name")
        printf '%s\n' "$imports" | grep -i -e "kernel32.dll$" -e "api-ms-win-crt-runtime-l1-1-0.dll$" | sort -u
        echo "$program imports of msvcrt.dll, GCC's runtime, winpthreads or mcfgthreads: $(printf '%s\n' "$imports" | grep -c -i -e msvcrt.dll -e libgcc -e libstdc -e libssp -e libatomic -e libgomp -e libquadmath -e libwinpthread -e libmcfgthread)"
      done
    }
  '';

  helloCScript = writeText "hello-c.sh" ''
    out=$1
    compiler=$2
    gcc=$2/bin/gcc.exe
    prefix=$3/bin/
    ${peHeader}
    ${ownPrograms}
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
      : > empty.c
      echo "lines of -v naming /usr/local/include: $("$gcc" -v -E -o empty.i empty.c 2>&1 | tr -d '\r' | grep -c /usr/local/include)"
      "''${prefix}objdump.exe" -p hello.exe | grep "DLL Name"
      "''${prefix}nm.exe" -p hello.exe | tr -d '\r' | grep -e " T __divmodti4$" -e " T __mulbitint3$" | cut -d " " -f 2- | sort
      echo "CodeView entries: $("''${prefix}objdump.exe" -p hello.exe | grep -c "(format RSDS")"
      echo "debugging sections: $("''${prefix}objdump.exe" -h hello.exe | grep -c " \.debug_")"
      pe_header hello.exe
      own_programs bin/gcc.exe libexec/gcc/x86_64-w64-mingw32/16.2.0/cc1.exe
    } | tr -d '\r' > "$out"
  '';

  helloCxxScript = writeText "hello-cxx.sh" ''
    out=$1
    compiler=$2
    gxx=$2/bin/g++.exe
    prefix=$3/bin/
    ${peHeader}
    ${ownPrograms}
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
      own_programs bin/g++.exe libexec/gcc/x86_64-w64-mingw32/16.2.0/cc1plus.exe
    } | tr -d '\r' > "$out"
  '';

  cLibraryScript = writeText "c-library.sh" ''
    out=$1
    gcc=$2/bin/gcc.exe
    cat > c-library.c <<'EOF'
    ${builtins.readFile ./gcc-native-x86_64/c-library.c}EOF
    "$gcc" -O2 -o c-library.exe c-library.c
    "$gcc" -O2 -ffast-math -S -o c-library.s c-library.c
    status=0
    ./c-library.exe > run.txt || status=$?
    {
      cat run.txt
      echo "c-library.exe exits $status"
      echo "fprem and fprem1 with -ffast-math: $(grep -c fprem c-library.s)"
    } | tr -d '\r' > "$out"
  '';

  dllExitScript = writeText "dll-exit.sh" ''
    out=$1
    bin=$2/bin
    cat > dll-exit.cc <<'EOF'
    ${builtins.readFile ./gcc-native-x86_64/dll-exit.cc}EOF
    cat > dll-exit.c <<'EOF'
    ${builtins.readFile ./gcc-native-x86_64/dll-exit.c}EOF
    "$bin/g++.exe" -shared -Wl,--wrap=free -o library.dll dll-exit.cc
    "$bin/gcc.exe" -o program.exe dll-exit.c library.dll
    status=0
    ./program.exe > run.txt || status=$?
    {
      cat run.txt
      echo "program.exe exits $status"
    } | tr -d '\r' > "$out"
  '';

  stampsScript = import ../lib/stamps.nix writeText;
in
{
  hello-c = kaem.runCommand "gcc-native-x86_64-hello-c" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${helloCScript} ''${out} ${gcc-native-x86_64} ${binutils-native-x86_64}
  '';

  hello-cxx = kaem.runCommand "gcc-native-x86_64-hello-cxx" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${helloCxxScript} ''${out} ${gcc-native-x86_64} ${binutils-native-x86_64}
  '';

  c-library = kaem.runCommand "gcc-native-x86_64-c-library" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${cLibraryScript} ''${out} ${gcc-native-x86_64}
  '';

  dll-exit = kaem.runCommand "gcc-native-x86_64-dll-exit" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${dllExitScript} ''${out} ${gcc-native-x86_64}
  '';

  stamps = kaem.runCommand "gcc-native-x86_64-stamps" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${stampsScript} ''${out} ${gcc-native-x86_64}
  '';
}
