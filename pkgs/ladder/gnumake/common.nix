# What GNU make 4.4.1's two builds share: gnumake, which tinycc-native
# compiles in one kaem script, and gnumake-native, which the stdenv's GCC
# compiles.  Both build the archive's sources the way make's own
# build_w32.bat does, so the archive, the list of sources, the names of their
# objects and the edits made to them are defined here, once.
#
# The edits are a list of { file; match; replacement; }, each replacing the
# one place in a file where match is, in the order they are made.  The
# first five are nixpkgs' second patch to make: they take /usr/gnu/include,
# /usr/local/include and /usr/include out of the directories make searches
# for an included makefile, and /lib and /usr/lib out of those it searches
# for -l<name>.  On Windows those resolve against the current drive's root,
# which no derivation names, so each is replaced by an empty comment, since
# kaem drops an argument that is empty or a single space.
#
# The sixth is for the time zone.  make holds a file's time as an unsigned
# number, so a time before 1970, negative as the C runtime gives it, wraps
# around to the newest time make can hold.  The store dates every file one
# second after 1970 began, UTC, and in a time zone west of UTC, such as US
# Eastern, msvcrt gives that time as -1, as does the UCRT.  Each header in
# the store would be newer than anything compiled from it: make would print
# "Timestamp out of range" for each and compile a package's objects again on
# every make it ran.  src/file.c is edited to take a negative time as the
# oldest time make holds, which a time before 1970 is.
{ fetchurl }:
let
  version = "4.4.1";

  tarball = fetchurl {
    url = "mirror://gnu/make/make-${version}.tar.gz";
    hash = "sha256-3Rb7HWe/q3mnL16DkHNcSePo5wtJRaFasfgd23hlj7M=";
  };

  # build_w32.bat's sources, in its order, less src/w32/compat/dirent.c,
  # which it compiles last when the compiler's C library has no dirent, as
  # TinyCC's has none and GCC's has.
  sources = [
    "src/ar.c"
    "src/arscan.c"
    "src/commands.c"
    "src/default.c"
    "src/dir.c"
    "src/expand.c"
    "src/file.c"
    "src/function.c"
    "src/getopt.c"
    "src/getopt1.c"
    "src/guile.c"
    "src/hash.c"
    "src/implicit.c"
    "src/job.c"
    "src/load.c"
    "src/loadapi.c"
    "src/main.c"
    "src/misc.c"
    "src/output.c"
    "src/read.c"
    "src/remake.c"
    "src/remote-stub.c"
    "src/rule.c"
    "src/shuffle.c"
    "src/signame.c"
    "src/strcache.c"
    "src/variable.c"
    "src/version.c"
    "src/vpath.c"
    "src/w32/pathstuff.c"
    "src/w32/w32os.c"
    "src/w32/compat/posixfcn.c"
    "src/w32/subproc/misc.c"
    "src/w32/subproc/sub_proc.c"
    "src/w32/subproc/w32err.c"
    "lib/fnmatch.c"
    "lib/glob.c"
    "lib/getloadavg.c"
  ];

  # src/misc.c and src/w32/subproc/misc.c share a name, so each object is
  # named for its whole path.
  objectOf = source: builtins.replaceStrings [ "/" ".c" ] [ "-" ".o" ] source;

  # A search-path edit takes one quoted directory, and the comma after it,
  # out of an array of them in make's source.
  searchPathEdit = file: path: {
    inherit file;
    match = "\"${path}\",";
    replacement = "/**/";
  };

  # The time edit keeps the line it matches and follows it with an early
  # return of the oldest time make holds for a negative one.
  fileTimeMatch = "int offset = ORDINARY_MTIME_MIN + (FILE_TIMESTAMP_HI_RES ? ns : 0);";

  edits = [
    (searchPathEdit "src/read.c" "/usr/gnu/include")
    (searchPathEdit "src/read.c" "/usr/local/include")
    (searchPathEdit "src/read.c" "/usr/include")
    (searchPathEdit "src/remake.c" "/lib")
    (searchPathEdit "src/remake.c" "/usr/lib")
    {
      file = "src/file.c";
      match = fileTimeMatch;
      replacement = "${fileTimeMatch} if (stamp < 0) return ORDINARY_MTIME_MIN;";
    }
  ];
in
{
  inherit
    version
    tarball
    sources
    objectOf
    edits
    ;
}
