# GNU make 4.4.1 compiled by the package set's stdenv, so by its native
# x86_64 GCC, for builds whose shell is bash, as nixpkgs' bootstrap rebuilds
# make with each stage's compiler.
#
# gnumake, which the seed stdenv and the stdenv run, is compiled by TinyCC,
# and src/config.h.W32 defines BATCH_MODE_ONLY_SHELL where __TINYC__ is
# defined.  Such a make runs each recipe that needs a shell by writing it to
# a temporary file, which src/job.c opens with _fdopen (fd, "wt") so that
# each line ends in CR LF, and running $(SHELL) on the file.  busybox-w32's
# sh runs such a file.  bash keeps the CR as part of each line's last word,
# so `> made.out` opens made.out<CR>, which Windows refuses, and `grep -q x
# check.out` reads check.out<CR>.  Compiled by GCC, the config leaves
# BATCH_MODE_ONLY_SHELL undefined, and make runs a recipe as $(SHELL) -c
# "<line>", with no file.  gnumake stays as it is, since a change to it
# rebuilds every rung above it.
#
# The build is make's build_w32.bat in its gcc mode, with no configure and no
# shell of Windows: src/config.h.W32 as the config, the sources gnumake
# compiles but src/w32/compat/dirent.c, which MinGW-w64's C library supplies
# (src/w32/include/dirent.h takes its <dirent.h> where __MINGW32__ is
# defined), and build_w32.bat's flags for gcc less -gdwarf-2 -g3, since GCC's
# debugging information names the directory it ran in and the stdenv has no
# phase that strips it (pkgs/stdenv/windows/config.site says why).
# __MINGW32__ stays defined, as GCC defines it: the config reads it as
# MinGW's headers being present, which GCC's are, where gnumake undefines
# the one TinyCC defines.  -mthreads stays, which defines _MT and links
# libmingwthrd, for the threads src/w32/subproc/sub_proc.c starts with
# _beginthreadex.
#
# The link names no import library and no optimization flag.  build_w32.bat's
# list is the one Visual C++ links, and GCC links kernel32, user32, advapi32
# and shell32 itself, which hold every function make calls, among them
# wsprintfA and InitializeSecurityDescriptor.  No import library is made for
# the objects make's load directive loads, as gnumake makes none.
#
# make's sources take the edits common.nix lists, as gnumake's do: the
# search-path directories that resolve against the current drive's root, and
# a time before 1970.  replaceOnce makes each with awk, which replaces the
# text as it is, and stops the build unless the file holds it exactly once.
{
  stdenv,
  fetchurl,
  lib,
}:
let
  inherit (import ../gnumake/common.nix { inherit fetchurl; })
    version
    tarball
    sources
    objectOf
    edits
    ;

  # The edits as calls of replaceOnce, with each word as the shell reads it
  # as it is.
  editCommands = builtins.concatStringsSep "\n" (
    map (
      edit:
      "replaceOnce ${lib.escapeShellArg edit.file} ${lib.escapeShellArg edit.match} ${lib.escapeShellArg edit.replacement}"
    ) edits
  );

  cflags = builtins.concatStringsSep " " [
    "-mthreads"
    "-Wall"
    "-std=gnu99"
    "-O2"
    "-I src"
    "-I lib"
    "-I src/w32/include"
    "-DHAVE_CONFIG_H"
  ];
in
stdenv.mkDerivation {
  name = "gnumake-native-${version}";
  src = tarball;

  # src/config.h.W32 is the configuration, in place of what configure would
  # write, and lib's two headers come from their templates, as build_w32.bat
  # copies them.
  dontConfigure = true;

  preConfigure = ''
    cp src/config.h.W32 src/config.h
    cp lib/glob.in.h lib/glob.h
    cp lib/fnmatch.in.h lib/fnmatch.h
    # replaceOnce FILE TEXT WITH.  The text reaches awk through the
    # environment, where nothing in it is read as an escape.
    replaceOnce() {
      before=$2 after=$3 awk '
        BEGIN { before = ENVIRON["before"]; after = ENVIRON["after"] }
        {
          line = $0
          out = ""
          while ((at = index(line, before)) > 0) {
            out = out substr(line, 1, at - 1) after
            line = substr(line, at + length(before))
            found++
          }
          print out line
        }
        END { exit (found != 1) }
      ' "$1" > "$1.edited" || {
        echo "gnumake-native: $1 has not exactly one occurrence of $2" >&2
        exit 1
      }
      mv "$1.edited" "$1"
    }
    ${editCommands}
  '';

  buildPhase = ''
    ${builtins.concatStringsSep "\n" (
      map (source: "$CC ${cflags} -c -o ${objectOf source} ${source}") sources
    )}
    $CC -mthreads -o make.exe ${builtins.concatStringsSep " " (map objectOf sources)}
  '';

  installPhase = ''
    mkdir -p "$out/bin"
    cp make.exe "$out/bin"
  '';
}
// {
  # gnumake lists the archive.
  srcs = [ ];
}
