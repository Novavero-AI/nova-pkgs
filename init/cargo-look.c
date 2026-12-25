/* Stands in for a program that a build script runs, under the program's name
   (cargo-look.sh): writes a line with the crate of the script, its version, this
   program's path and its arguments, a tab between each two, into a file in the
   directory ASKED, and fails.

   Built with REAL, the path of pkg-config, it runs that one, and writes the line
   and fails only where that one does not have what it is asked for.  */
#include <process.h>
#include <stdio.h>
#include <stdlib.h>
#include <windows.h>

int
main (int argc, char **argv)
{
  char program[MAX_PATH], file[MAX_PATH];
  const char *crate = getenv ("CARGO_PKG_NAME");
  const char *version = getenv ("CARGO_PKG_VERSION");
  FILE *asked;
  int i;

#ifdef REAL
  /* An argument with spaces, a module and its version, arrives as several,
     which pkg-config reads as the same.  */
  if (_spawnv (_P_WAIT, REAL, (const char *const *) argv) == 0)
    return 0;
#endif

  /* Scripts run side by side, so each process has a file of its own.  */
  snprintf (file, sizeof file, "%s/%lu", ASKED, GetCurrentProcessId ());
  asked = fopen (file, "ab");
  if (!asked || !GetModuleFileNameA (NULL, program, sizeof program))
    {
      fprintf (stderr, "cannot write %s\n", file);
      return 1;
    }
  fprintf (asked, "%s\t%s\t%s", crate ? crate : "", version ? version : "",
           program);
  for (i = 1; i < argc; i++)
    fprintf (asked, "\t%s", argv[i]);
  fputc ('\n', asked);
  fclose (asked);
  return 1;
}
