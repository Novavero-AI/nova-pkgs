/* after.exe: imports plugin.dll, of which import-paths' bin holds a copy.  */
#include <stdio.h>

const char *plugin (void);

int
main (void)
{
  printf ("import: %s\n", plugin ());
  return 0;
}
