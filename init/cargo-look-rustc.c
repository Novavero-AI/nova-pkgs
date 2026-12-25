/* Stands in for rustc in a look at a Cargo project (cargo-look.sh), where cargo
   runs it as RUSTC_WRAPPER, with rustc's path and arguments.  Most of a project
   says nothing of what its build scripts need, so this has rustc compile what has
   a file in the directory UNITS, named CRATE@VERSION@TARGET, and for the rest
   does nothing and succeeds, which cargo takes for a compiled crate.  cargo runs
   each build script that it has compiled, so in place of one it leaves out, this
   puts itself, which does nothing when it is run with no argument.  Each folder
   that rustc is to find libraries in goes to a file in the directory FOLDERS, as
   cargo's own configuration may name some.  */
#include <io.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>

/* Runs this process's command line without its first word.  A copy of argv would
   need its quotes put back.  */
static int
run_rest (void)
{
  STARTUPINFOW startup = { .cb = sizeof startup };
  PROCESS_INFORMATION process;
  DWORD status = 1;
  wchar_t *rest = GetCommandLineW ();
  int quoted = 0;

  for (; *rest && (quoted || *rest != L' '); rest++)
    if (*rest == L'"')
      quoted = !quoted;
  while (*rest == L' ')
    rest++;
  if (!CreateProcessW (NULL, rest, NULL, NULL, TRUE, 0, NULL, NULL, &startup,
                       &process))
    {
      fprintf (stderr, "cannot run rustc: error %lu\n", GetLastError ());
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

int
main (int argc, char **argv)
{
  char self[MAX_PATH], file[MAX_PATH];
  const char *crate = getenv ("CARGO_PKG_NAME");
  const char *version = getenv ("CARGO_PKG_VERSION");
  const char *target = "", *folder = "";
  int i, checks = 1;

  if (argc == 1)
    return 0;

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
  if (!crate || !version || getenv ("NUM_JOBS"))
    return run_rest ();
  /* What a build script is built from is never only checked.  */
  snprintf (file, sizeof file, "%s/%s@%s@%s", UNITS, crate, version, target);
  if (!checks && !_access (file, 0))
    return run_rest ();

  if (strncmp (target, "build_script_", strlen ("build_script_")))
    return 0;
  snprintf (file, sizeof file, "%s/%s.exe", folder, target);
  /* A link, since Windows scans each new program before it first runs.  One that is
     there is from the check before, and cannot be replaced while this runs.  A copy
     serves where the file system has no links, or no more of them for one file.  */
  if (GetModuleFileNameA (NULL, self, sizeof self)
      && (CreateHardLinkA (file, self, NULL)
          || GetLastError () == ERROR_ALREADY_EXISTS
          || CopyFileA (self, file, FALSE)))
    return 0;
  fprintf (stderr, "cannot write %s: error %lu\n", file, GetLastError ());
  return 1;
}
