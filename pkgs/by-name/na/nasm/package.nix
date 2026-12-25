# NASM, the Netwide Assembler, built from source, as nixpkgs' nasm is.  It
# assembles x86 and x86-64 sources in its own syntax, which crates that carry
# assembly, and C libraries such as codecs, are written in.
#
# The release archive holds what the project's Perl scripts generate, so the
# build needs no Perl.  Its tests are Perl scripts, so the check after the
# install assembles a function, links it and runs it instead.
#
# The program carries a manifest that allows it paths longer than 260
# characters.  Its resource script takes the manifest's file name from a macro
# whose quotes the makefile escapes for a shell, and windres on Windows hands
# them to the preprocessor broken, so the script names the file itself.
#
# output-oob-fix.patch bounds the number of segments in a group of an OMF
# object, which the release writes past the end of an array.
{ stdenv, fetchurl }:
let
  version = "3.02";
in
stdenv.mkDerivation {
  pname = "nasm";
  inherit version;

  src = fetchurl {
    url = "https://www.nasm.us/pub/nasm/releasebuilds/${version}/nasm-${version}.tar.xz";
    sha256 = "87336eba53b4acfe917424ab5d500d2b0054d9f5148d35c2273ccf2cfb712f0d";
  };

  patches = [ ./output-oob-fix.patch ];

  postPatch = ''
    substituteInPlace win/manifest.rc --replace-fail MANIFEST_FILE '"manifest.xml"'
  '';

  enableParallelBuilding = true;

  # The license text of the strlcpy nasm holds, beside its own.
  postInstall = ''
    mkdir -p "$out/share/licenses/nasm"
    sed '/^#/,$d' stdlib/strlcpy.c > "$out/share/licenses/nasm/LICENSE.strlcpy.c"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    printf 'global answer\nsection .text\nanswer:\n  mov eax, 42\n  ret\n' > answer.asm
    printf 'int answer(void);\nint main(void) { return answer() != 42; }\n' > main.c
    "$prefix/bin/nasm.exe" -f win64 answer.asm -o answer.obj
    "$CC" main.c answer.obj -o answered.exe
    ./answered.exe
    runHook postInstallCheck
  '';

  meta = {
    homepage = "https://www.nasm.us/";
    description = "80x86 and x86-64 assembler designed for portability and modularity";
    group = "Build tools";
    mainProgram = "nasm";
  };
}
