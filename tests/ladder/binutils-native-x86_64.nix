# The package set's binutils-native-x86_64, as the native x86_64 (Windows) CI
# jobs build it.  Each check has busybox's sh run a script that writes
# lines to its output, without the carriage returns the C library's text-mode
# files end a line with, which CI compares with the file of this directory
# named for it.  A step that fails leaves its lines out.
#
# link is tests/ladder/binutils-x86_64.nix's, with the tools by their own
# names: dlltool makes an import library for kernel32's ExitProcess, as
# assembles a function that exits through it with 42, ar archives the
# object and ld links it as a program's entry point, which runs; then as,
# given --32, and ld, given the i386pe emulation, link a function that
# returns 42 as an i386 program's entry point, which runs too.  It writes
# what that check writes, which is the same, since the release and the
# target are the same, and then what makes these tools the native ones,
# for each of as.exe and ld.exe: the machine and optional header magic of
# its PE header, 0x8664 and 0x20b, an x86_64 PE32+ image, where
# binutils-x86_64's are i386 PE32; KERNEL32.dll and the UCRT's API
# set for a program's start, which every MinGW-w64 program imports, among the
# DLLs it imports, so that the count after them is known to read its import
# table; and how many of those DLLs are msvcrt.dll, GCC's runtime libraries,
# winpthreads or mcfgthreads, which is none, since gcc-x86_64 links the UCRT
# and its libgcc and these tools' libraries are static.
#
# import-library has ld link one DLL twice, in different seconds, with
# --no-insert-timestamp, and writes whether the two DLLs and the two import
# libraries are the same.
#
# stamps lists every program and DLL binutils-native-x86_64 installs with
# the TimeDateStamp of its COFF file header, as tests/ladder/gcc-latest.nix's
# stamps does, and CI compares the lines with
# tests/ladder/binutils-native-x86_64-stamps-answer.txt, which lists the
# programs the build installs, each with 0.
let
  inherit (import ../.. { })
    stage0-pe32
    busybox-w32
    binutils-native-x86_64
    ;
  inherit (stage0-pe32) writeText;
  kaem = import ./check.nix stage0-pe32.kaem;

  peHeader = import ../lib/pe-header.nix;

  linkScript = writeText "link.sh" ''
    out=$1
    bin=$2/bin
    ${peHeader}
    cat > kernel32.def <<'EOF'
    LIBRARY kernel32.dll
    EXPORTS
    ExitProcess
    EOF
    cat > answer.s <<'EOF'
        .text
        .globl answer
    answer:
        subq $40, %rsp
        movl $42, %ecx
        call *__imp_ExitProcess(%rip)
    EOF
    cat > answer32.s <<'EOF'
        .text
        .globl _answer
    _answer:
        movl $42, %eax
        ret
    EOF
    "$bin/dlltool.exe" --input-def kernel32.def --output-lib libkernel32.a
    "$bin/as.exe" -o answer.o answer.s
    "$bin/ar.exe" rc libanswer.a answer.o
    "$bin/ld.exe" --no-insert-timestamp -e answer -o answer.exe answer.o libkernel32.a
    status=0
    ./answer.exe || status=$?
    "$bin/as.exe" --32 -o answer32.o answer32.s
    "$bin/ld.exe" -m i386pe --no-insert-timestamp -e _answer -o answer32.exe answer32.o
    status32=0
    ./answer32.exe || status32=$?
    {
      "$bin/ld.exe" --version | head -n 1
      "$bin/nm.exe" -g -p answer.o
      "$bin/ar.exe" t libanswer.a
      "$bin/objdump.exe" -f answer.exe | grep 'file format'
      pe_header answer.exe
      echo "answer.exe exits $status"
      "$bin/nm.exe" -g answer32.o
      "$bin/objdump.exe" -f answer32.exe | grep 'file format'
      pe_header answer32.exe
      echo "answer32.exe exits $status32"
      for program in bin/as.exe bin/ld.exe; do
        (cd "$2" && pe_header "$program")
        imports=$(cd "$2" && "$bin/objdump.exe" -p "$program" | tr -d '\r' | grep "DLL Name")
        printf '%s\n' "$imports" | grep -i -e "kernel32.dll$" -e "api-ms-win-crt-runtime-l1-1-0.dll$" | sort -u
        echo "$program imports of msvcrt.dll, GCC's runtime, winpthreads or mcfgthreads: $(printf '%s\n' "$imports" | grep -c -i -e msvcrt.dll -e libgcc -e libstdc -e libssp -e libatomic -e libgomp -e libquadmath -e libwinpthread -e libmcfgthread)"
      done
    } | tr -d '\r' > "$out"
  '';

  importLibraryScript = writeText "import-library.sh" ''
    out=$1
    bin=$2/bin
    cat > answer.s <<'EOF'
        .text
        .globl answer
    answer:
        movl $42, %eax
        ret
    EOF
    "$bin/as.exe" -o answer.o answer.s
    link() {
      "$bin/ld.exe" -shared --no-insert-timestamp -e 0 -o "$1/answer.dll" --out-implib "$1/libanswer.dll.a" answer.o
    }
    mkdir first second
    link first
    # An archive gives its members' times in whole seconds.
    sleep 1
    link second
    for file in answer.dll libanswer.dll.a; do
      cmp "first/$file" "second/$file" && echo "two links write the same $file"
    done > "$out"
  '';

  stampsScript = import ../lib/stamps.nix writeText;
in
{
  link = kaem.runCommand "binutils-native-x86_64-link" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${linkScript} ''${out} ${binutils-native-x86_64}
  '';

  import-library = kaem.runCommand "binutils-native-x86_64-import-library" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${importLibraryScript} ''${out} ${binutils-native-x86_64}
  '';

  stamps = kaem.runCommand "binutils-native-x86_64-stamps" { } ''
    ${busybox-w32}/bin/busybox.exe sh ${stampsScript} ''${out} ${binutils-native-x86_64}
  '';
}
