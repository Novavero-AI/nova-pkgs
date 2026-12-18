# SPDX-License-Identifier: GPL-3.0-or-later

# The Mes C library as sources for TinyCC, bundled as libc.c, libtcc1.c and
# libgetopt.c from the lists configure-lib.sh makes for gcc, whose files
# TinyCC compiles too, with the startup, crt1.c.
#
# crt1.c is the only startup file, since lib/windows has no other (Linux's
# crti.c and crtn.c are empty).  ldexpl.c comes in the fork's list.  The
# library has no include link to the tree's headers, which would need a
# symlink the Windows library does not have; they stay in mes.srcPrefix's
# include, which a tcc's include path names.
{ kaem, mes }:
let
  sourcesJson = builtins.fromJSON (builtins.readFile ./sources.json);

  pname = "mes-libc";
  inherit (mes.compiler) version;

  arch = "x86";

  sources = sourcesJson."${arch}.windows.gcc";
  inherit (sources) libtcc1_SOURCES libc_gnu1_SOURCES libc_gnu2_SOURCES;

  # In two calls to catm: a stage0-pe32 program's argv has room for 255
  # arguments, and the two lists are 269 files.
  firstLibc = libc_gnu1_SOURCES;
  lastLibc = libc_gnu2_SOURCES;
in
kaem.runCommand "${pname}-${version}" { inherit pname version; } ''
  cd ${mes.srcPrefix}

  # mescc compiled libc.a
  mkdir -p ''${out}/lib/${arch}-mes

  # libc.c
  catm ''${TMPDIR}/first.c ${firstLibc}
  catm ''${out}/lib/libc.c ''${TMPDIR}/first.c ${lastLibc}

  # crt1.c
  cp lib/windows/${arch}-mes-gcc/crt1.c ''${out}/lib/crt1.c

  # libtcc1.c
  catm ''${out}/lib/libtcc1.c ${libtcc1_SOURCES}

  # getopt.c
  cp lib/posix/getopt.c ''${out}/lib/libgetopt.c
''
# The flags a tcc compiles these with, carried as the library's CFLAGS.
// {
  CFLAGS = "-std=c11";
}
