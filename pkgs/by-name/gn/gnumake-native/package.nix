# GNU make 4.4.1 compiled by the bootstrap stdenv, so by the native x86_64
# GCC, for the package set's stdenv, whose builds' shell is bash, as
# nixpkgs' bootstrap rebuilds make with each stage's compiler.
#
# gnumake, which the seed stdenv and the bootstrap stdenv run, is compiled by
# TinyCC, and src/config.h.W32 defines BATCH_MODE_ONLY_SHELL where __TINYC__
# is defined.  Such a make runs each recipe that needs a shell by writing it
# to a temporary file, which src/job.c opens with _fdopen (fd, "wt") so that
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
# debugging information names the directory it ran in and the bootstrap
# stdenv has no phase that strips it (pkgs/stdenv/windows/config.site says why).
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
#
# One edit is gnumake-native's alone, to how make starts a #! script.  make
# runs a recipe line of plain words itself, and for a script it finds on PATH
# it reads the first line, keeps the base name of the interpreter that names,
# and starts `<interpreter> <script> <arguments>` with CreateProcess given no
# program name.  CreateProcess then searches the directory of make, the
# current directory and the system directories before PATH, and on a host
# with WSL the system directory holds a bash.exe that is not the bash a
# script in the store names.  The edit looks the interpreter up on the
# makefile's PATH, with the function that looked the script up, and names the
# path it finds as the program; an interpreter PATH does not hold is left to
# CreateProcess's own search.  gnumake keeps the build it has, for the reason
# given above.
{
  stdenv,
  fetchurl,
  lib,
}:
let
  pname = "gnumake-native";

  # The ladder's gnumake compiles the same archive with the same sources and
  # edits, so its directory states them for both.
  inherit (import ../../../ladder/gnumake/common.nix { inherit fetchurl; })
    version
    tarball
    sources
    objectOf
    edits
    ;

  # process_begin gives CreateProcess no program, so that it searches for one,
  # where it has the interpreter of a #! script to start (buf holds the
  # script's first line, and shell_name the interpreter that names, with any
  # arguments after it).  The replacement keeps that line and then looks the
  # interpreter up on the makefile's PATH, as find_file looked the script up
  # (it opens the file it finds, so the handle is closed), and names the path
  # found as the program.  exec_fname holds the script's path until then,
  # which is in the command line by that point, so it takes the interpreter's.
  interpreterEdit = {
    file = "src/w32/subproc/sub_proc.c";
    match = "exec_path = 0;  /* Search for the program in %Path% */";
    replacement = ''
      exec_path = 0;  /* Search for the program in %Path% */
                      if (shell_name && strncmp(buf, "#!", 2) == 0) {
                              char interpreter[MAX_PATH];
                              size_t length = strcspn(shell_name, " \t");

                              if (length < sizeof(interpreter)) {
                                      HANDLE handle;

                                      memcpy(interpreter, shell_name, length);
                                      interpreter[length] = 0;
                                      handle = find_file(interpreter, path_var, exec_fname, sizeof(exec_fname));
                                      if (handle != INVALID_HANDLE_VALUE) {
                                              CloseHandle(handle);
                                              exec_path = exec_fname;
                                      }
                              }
                      }'';
  };

  # The edits as calls of replaceOnce, with each word as the shell reads it
  # as it is.
  editCommands = builtins.concatStringsSep "\n" (
    map (
      edit:
      "replaceOnce ${lib.escapeShellArg edit.file} ${lib.escapeShellArg edit.match} ${lib.escapeShellArg edit.replacement}"
    ) (edits ++ [ interpreterEdit ])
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
  name = "${pname}-${version}";
  inherit pname;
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
