# GNU make 4.4.1 compiled by the native x86_64 GCC, for the package set's
# stdenv, whose builds' shell is bash.  The bootstrap stdenv builds it.
#
# gnumake, the make of the seed and bootstrap stdenvs, does not serve there.
# TinyCC compiles it, and make's Windows configuration then has it run each
# recipe that needs a shell by writing the recipe to a temporary file, whose
# lines end in CR LF, and running $(SHELL) on the file.  busybox-w32's sh runs
# such a file.  bash keeps the CR as part of each line's last word, so
# `>made.out` opens made.out<CR>, which Windows refuses.  Compiled by GCC,
# make runs a recipe as $(SHELL) -c "<line>", with no file.
#
# The build is that of make's build_w32.bat in its gcc mode, with no configure
# and no shell of Windows.  The link names no import library, since GCC links
# kernel32, user32, advapi32 and shell32 itself, which hold every function
# make calls.  No import library is made for the objects make's load directive
# loads, as gnumake makes none.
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

  # gnumake-native's own edit, to how make starts a #! script.  make runs a
  # recipe line of plain words itself.  For a script it finds on PATH it reads
  # the first line, keeps the base name of the interpreter that names, and
  # starts `<interpreter> <script> <arguments>` with CreateProcess given no
  # program name.  CreateProcess searches make's directory, the current
  # directory and the system directories before PATH, and on a host with WSL
  # the system directory holds a bash.exe that is not the one a script in the
  # store names.  gnumake has no such edit, since a change to it rebuilds
  # every rung above it.
  #
  # The replacement keeps the line it matches and then looks the interpreter
  # up on the makefile's PATH, as find_file looked the script up (it opens the
  # file it finds, so the handle is closed), and names the path found as the
  # program.  buf holds the script's first line, and shell_name the
  # interpreter that names, with any arguments after it.  exec_fname holds the
  # script's path until then, which is in the command line by that point, so
  # it takes the interpreter's.  An interpreter PATH does not hold is left to
  # CreateProcess's own search.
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

  # build_w32.bat's flags for gcc, less -gdwarf-2 -g3: GCC's debugging
  # information names the directory it ran in, and the bootstrap stdenv has no
  # phase that strips it.  -mthreads defines _MT and links libmingwthrd, for
  # the threads make starts with _beginthreadex.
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
