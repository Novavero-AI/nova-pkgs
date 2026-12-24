# GNU make, as nixpkgs' minimal-bootstrap/gnumake builds it with tinycc
# (nixpkgs 60cbef83e025a167470f66fae093dc9f261cb8fc), for Windows: the
# sources and flags of make's own build_w32.bat in its tcc mode, compiled by
# tinycc-native in one kaem script, with no configure and no shell.
#
# build_w32.bat compiles against TinyCC's own headers, with -D_MSC_VER for
# the compiler make's Windows config (src/config.h.W32) then assumes.  That
# config reads __MINGW32__ as MinGW's headers being present, which provide
# sys/param.h, strings.h and unistd.h where TinyCC's do not, so make
# compiles with tinycc-native's predefined __MINGW32__ undefined.
#
# make's sources take the edits common.nix lists, which are nixpkgs' second
# patch and a time before 1970.  Its first patch concerns the Unix shell and
# its third Mes's C library; neither applies.
#
# The link takes user32 for wsprintfA and an import library for advapi32,
# whose InitializeSecurityDescriptor make calls before every child process
# and which TinyCC ships no .def for.  tcc writes make.def beside make.exe,
# the import library for the gmk_* functions make exports to the objects
# its load directive loads.
{
  fetchurl,
  stage0-pe32,
  tinycc-native,
}:
let
  inherit (stage0-pe32) kaem;
  inherit (import ./common.nix { inherit fetchurl; })
    version
    tarball
    sources
    objectOf
    edits
    ;

  pname = "gnumake";

  # TinyCC's import library format, with the one name make takes from
  # advapi32.dll.
  advapi32 = builtins.toFile "advapi32.def" ''
    LIBRARY advapi32.dll

    EXPORTS
    InitializeSecurityDescriptor
  '';

  # kaem reads \" in a quoted argument as a quote, which the C text of an
  # edit has in its strings.
  kaemQuote = builtins.replaceStrings [ "\"" ] [ "\\\"" ];
  replaceCommand =
    edit:
    "replace --file ${edit.file} --output ${edit.file} --match-on \"${kaemQuote edit.match}\" --replace-with \"${kaemQuote edit.replacement}\"";

  # build_w32.bat's sources for tcc, which compiles src/w32/compat/dirent.c
  # last, as TinyCC's C library has no dirent.
  tccSources = sources ++ [ "src/w32/compat/dirent.c" ];

  cc = "${tinycc-native.compiler}/bin/tcc.exe";

  # build_w32.bat's tcc flags, less -mthreads, which TinyCC ignores, with
  # its configuration headers placed beside the sources it builds.
  cflags = builtins.concatStringsSep " " [
    "-Wall"
    "-std=c11"
    "-O2"
    "-I src"
    "-I lib"
    "-I src/w32/include"
    "-D_cdecl="
    "-D_MSC_VER"
    "-U__MINGW32__"
    "-DHAVE_CONFIG_H"
  ];
in
kaem.runCommand "${pname}-${version}" tinycc-native.env ''
  ungz --file ${tarball} --output make.tar
  untar --file make.tar
  cd make-${version}

  cp src/config.h.W32 src/config.h
  cp lib/glob.in.h lib/glob.h
  cp lib/fnmatch.in.h lib/fnmatch.h

  ${builtins.concatStringsSep "\n" (map replaceCommand edits)}

  ${builtins.concatStringsSep "\n" (
    map (source: "${cc} ${cflags} -c -o ${objectOf source} ${source}") tccSources
  )}

  mkdir -p ''${out}/bin
  ${cc} -B ${tinycc-native.libs}/lib -o ''${out}/bin/make.exe ${
    builtins.concatStringsSep " " (map objectOf tccSources)
  } -luser32 ${advapi32}
  chmod 555 ''${out}/bin/make.exe
''
// {
  srcs = [ tarball ];
}
