# SQLite, an SQL database in one file of C: sqlite3.dll, by the name that
# sqlite.org gives it, the static library, and sqlite3.exe, which holds the
# library itself.
#
# The parts of it that are left out unless asked for are those that nixpkgs asks
# for, since a program that uses one, as rusqlite does for its features, fails to
# link with a library that has it not.
#
# It is two C files, the library's and the program's, which are compiled here
# without its configure script.  The archive has no tests.
#
#   nova-nix build . -A sqlite
#   .\result\bin\sqlite3.exe --version
{ stdenv, fetchurl }:
let
  version = "3.55.0";
in
stdenv.mkDerivation {
  pname = "sqlite";
  inherit version;

  src = fetchurl {
    url = "https://www.sqlite.org/2026/sqlite-autoconf-3550000.tar.gz";
    sha256 = "1d9c4569215c99f8e8e1c4a8aa405a89105de45bb1ce010a6bfba9dfa74049e8";
  };

  defines = [
    "-DSQLITE_ENABLE_COLUMN_METADATA"
    "-DSQLITE_ENABLE_DBSTAT_VTAB"
    "-DSQLITE_ENABLE_FTS3"
    "-DSQLITE_ENABLE_FTS3_PARENTHESIS"
    "-DSQLITE_ENABLE_FTS3_TOKENIZER"
    "-DSQLITE_ENABLE_FTS4"
    "-DSQLITE_ENABLE_FTS5"
    "-DSQLITE_ENABLE_GEOPOLY"
    "-DSQLITE_ENABLE_MATH_FUNCTIONS"
    "-DSQLITE_ENABLE_PERCENTILE"
    "-DSQLITE_ENABLE_PREUPDATE_HOOK"
    "-DSQLITE_ENABLE_RBU"
    "-DSQLITE_ENABLE_RTREE"
    "-DSQLITE_ENABLE_SESSION"
    "-DSQLITE_ENABLE_STMT_SCANSTATUS"
    "-DSQLITE_ENABLE_UNLOCK_NOTIFY"
    "-DSQLITE_SOUNDEX"
    "-DSQLITE_SECURE_DELETE"
    "-DSQLITE_MAX_VARIABLE_NUMBER=250000"
    "-DSQLITE_MAX_EXPR_DEPTH=10000"
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    gcc -O2 $defines -c sqlite3.c
    gcc -shared sqlite3.o -o sqlite3.dll -Wl,--out-implib,libsqlite3.dll.a
    "$AR" rcs libsqlite3.a sqlite3.o
    gcc -O2 $defines shell.c sqlite3.o -o sqlite3.exe
    sed -e "s|@prefix@|$prefix|; s|@PACKAGE_VERSION@|$version|" \
      -e 's|@exec_prefix@|''${prefix}|; s|@libdir@|''${prefix}/lib|; s|@includedir@|''${prefix}/include|' \
      -e 's|@LDFLAGS_[A-Z]*@||g' sqlite3.pc.in > sqlite3.pc
    runHook postBuild
  '';

  # A program linked with the DLL uses one of the parts, and sqlite3.exe runs.
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    cat > check.c << 'EOF'
    #include "sqlite3.h"
    int main (void)
    {
      sqlite3 *db;
      return sqlite3_open (":memory:", &db) != SQLITE_OK
             || sqlite3_exec (db, "CREATE VIRTUAL TABLE t USING fts5(words)", 0, 0, 0) != SQLITE_OK
             || sqlite3_close (db) != SQLITE_OK;
    }
    EOF
    gcc check.c -o check.exe -L. -lsqlite3
    ./check.exe
    [[ $(./sqlite3.exe :memory: 'SELECT sqlite_version()') == "$version"* ]]
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$prefix"/{bin,include,lib/pkgconfig}
    cp sqlite3.exe sqlite3.dll "$prefix/bin"
    cp sqlite3.h sqlite3ext.h "$prefix/include"
    cp libsqlite3.a libsqlite3.dll.a "$prefix/lib"
    cp sqlite3.pc "$prefix/lib/pkgconfig"
    runHook postInstall
  '';

  meta = {
    homepage = "https://www.sqlite.org/";
    description = "Self-contained, serverless, transactional SQL database engine";
    group = "Libraries";
    mainProgram = "sqlite3";
  };
}
