/* Calls dll-exit.cc's DLL and exits.  */
#include <stdio.h>

__declspec (dllimport) int called (void);

int
main (void)
{
  printf ("%d call\n", called ());
  return 0;
}
