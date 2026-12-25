/* Stands in for rustc, and for the C and the C++ compiler, in a look at a Cargo
   project (cargo-look.sh).

   cargo runs it as RUSTC_WRAPPER, with rustc's path and arguments.  Most of a project
   says nothing of what its build scripts need, so this has rustc compile what has
   a file in the directory UNITS, named CRATE@VERSION@TARGET, and for the rest
   does nothing and succeeds, which cargo takes for a compiled crate.  cargo runs
   each build script that it has compiled, so in place of one it leaves out, this
   puts itself, which does nothing when it is run with no argument.  Each folder
   that rustc is to find libraries in goes to a file in the directory FOLDERS, as
   cargo's own configuration may name some.

   The cc crate, with which build scripts compile C, runs it as gcc.exe or g++.exe, in
   place of the program of that name in the directory COMPILERS.  Most of the C goes
   into a library that a look links nothing with, so a source of a crate has only its
   headers found, which fails where one is missing, as a compile does, and its object is
   a copy of the empty object EMPTY.  Compiled as in a build are
     - the C of a crate that has a file in UNITS, named CRATE@VERSION@, since a program
       that runs may be linked with it
     - a file that a script writes to OUT_DIR, with which it tries the compiler
     - what CMake or make runs, which may try the compiler too: make sets MAKELEVEL,
       and CMake does not name an object by its whole path.  */
#include <io.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>

/* The first word of a command that runs a program of COMPILERS.  */
#define WIDE(text) L##text
#define PROGRAM_IN(folder, name) L"\"" WIDE (folder) L"/" WIDE (name) L"\" "
#define PROGRAM(name) PROGRAM_IN (COMPILERS, name)

/* Runs this process's command line with FIRST in place of its first word.  A copy of
   argv would need its quotes put back.  */
static int
run (const wchar_t *first)
{
  STARTUPINFOW startup = { .cb = sizeof startup };
  PROCESS_INFORMATION process;
  DWORD status = 1;
  wchar_t *rest = GetCommandLineW (), *line;
  int quoted = 0;

  for (; *rest && (quoted || *rest != L' '); rest++)
    if (*rest == L'"')
      quoted = !quoted;
  while (*rest == L' ')
    rest++;
  line = malloc ((wcslen (first) + wcslen (rest) + 1) * sizeof *line);
  if (!line)
    {
      fprintf (stderr, "no memory for a command line\n");
      return 1;
    }
  wcscpy (line, first);
  wcscat (line, rest);
  if (!CreateProcessW (NULL, line, NULL, NULL, TRUE, 0, NULL, NULL, &startup,
                       &process))
    {
      fprintf (stderr, "cannot run %ls: error %lu\n", line, GetLastError ());
      return 1;
    }
  WaitForSingleObject (process.hProcess, INFINITE);
  GetExitCodeProcess (process.hProcess, &status);
  return (int) status;
}

/* Each process has a file of its own, since many run at a time.  */
static void
keep_folder (const char *folder)
{
  char file[MAX_PATH];
  FILE *out;

  snprintf (file, sizeof file, "%s/%lu", FOLDERS, GetCurrentProcessId ());
  out = fopen (file, "ab");
  if (!out || fprintf (out, "%s\n", folder) < 0 || fclose (out))
    {
      fprintf (stderr, "cannot write %s\n", file);
      exit (1);
    }
}

/* Whether UNITS has a file for this target of the crate that this runs for, or with no
   target for its C.  */
static int
needed (const char *target)
{
  char file[MAX_PATH];

  snprintf (file, sizeof file, "%s/%s@%s@%s", UNITS, getenv ("CARGO_PKG_NAME"),
            getenv ("CARGO_PKG_VERSION"), target);
  return !_access (file, 0);
}

/* The cc crate's command for an object in OUT_DIR ends with -c and the source.  */
static int
compile (const wchar_t *compiler, const wchar_t *headers, int argc, char **argv)
{
  const char *own = getenv ("OUT_DIR"), *source = argv[argc - 1], *object = NULL;
  int i, status;

  for (i = 1; i + 1 < argc; i++)
    if (!strcmp (argv[i], "-o"))
      object = argv[i + 1];
  if (!object || !own || getenv ("MAKELEVEL") || strncmp (object, own, strlen (own))
      || strcmp (argv[argc - 2], "-c") || *source == '-'
      || !strncmp (source, own, strlen (own)) || needed (""))
    return run (compiler);
  status = run (headers);
  /* The copy fails for a path that is too long for it, or that has letters outside the
     code page.  The compiler gets the command line as it is.  */
  return status || CopyFileA (EMPTY, object, FALSE) ? status : run (compiler);
}

int
main (int argc, char **argv)
{
  char self[MAX_PATH] = "", name[_MAX_FNAME], file[MAX_PATH];
  const char *target = "", *folder = "";
  int i, checks = 1;

  if (argc == 1)
    return 0;

  GetModuleFileNameA (NULL, self, sizeof self);
  _splitpath (self, NULL, NULL, name, NULL);
  if (!strcmp (name, "gcc"))
    return compile (PROGRAM ("gcc.exe"), PROGRAM ("gcc.exe") L"-M ", argc, argv);
  if (!strcmp (name, "g++"))
    return compile (PROGRAM ("g++.exe"), PROGRAM ("g++.exe") L"-M ", argc, argv);

  for (i = 1; i < argc; i++)
    if (!strncmp (argv[i], "--emit=", 7))
      checks = !strstr (argv[i], "link");
    else if (i + 1 < argc && !strcmp (argv[i], "--crate-name"))
      target = argv[i + 1];
    else if (i + 1 < argc && !strcmp (argv[i], "--out-dir"))
      folder = argv[i + 1];
    else if (!strncmp (argv[i], "-L", 2))
      {
        const char *searched = argv[i][2] || i + 1 == argc ? argv[i] + 2 : argv[++i];

        if (strncmp (searched, "dependency=", 11))
          keep_folder (searched);
      }

  /* cargo asks rustc about itself for no crate, and a build script, which has
     NUM_JOBS, may ask it too.  */
  if (!getenv ("CARGO_PKG_NAME") || getenv ("NUM_JOBS"))
    return run (L"");
  /* What a build script is built from is never only checked.  */
  if (!checks && needed (target))
    return run (L"");

  if (strncmp (target, "build_script_", strlen ("build_script_")))
    return 0;
  snprintf (file, sizeof file, "%s/%s.exe", folder, target);
  /* A link, since Windows scans each new program before it first runs.  One that is
     there is from the check before, and cannot be replaced while this runs.  A copy
     serves where the file system has no links, or no more of them for one file.  */
  if (CreateHardLinkA (file, self, NULL) || GetLastError () == ERROR_ALREADY_EXISTS
      || CopyFileA (self, file, FALSE))
    return 0;
  fprintf (stderr, "cannot write %s: error %lu\n", file, GetLastError ());
  return 1;
}
