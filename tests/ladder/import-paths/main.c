/* import-paths.exe: imports left.dll and right.dll at load time, right.dll
   delay-loaded as well, and loads plugin.dll by its name.  Prints a line for
   each.  */
#include <stdio.h>
#include <windows.h>

const char *left (void);
const char *right_now (void);
const char *right_later (void);

int
main (void)
{
  HMODULE module = LoadLibraryA ("plugin.dll");
  const char *(*plugin) (void);

  printf ("left.dll's answer: %s\n", left ());
  printf ("right.dll's answer: %s\n", right_now ());
  printf ("right.dll's answer, delay-loaded: %s\n", right_later ());
  if (module == NULL)
    {
      printf ("LoadLibrary: error %lu\n", GetLastError ());
      return 1;
    }
  plugin = (const char *(*) (void)) (void (*) (void)) GetProcAddress (module, "plugin");
  if (plugin == NULL)
    return 1;
  printf ("LoadLibrary: %s\n", plugin ());
  return 0;
}
