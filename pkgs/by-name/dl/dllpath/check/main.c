/* check.exe: imports hello.dll at load time and greet.dll delay-loaded,
   through mingw-w64's own delay-load helper.  */
#include <stdio.h>

const char *hello (void);
const char *greet (void);

int
main (void)
{
  printf ("%s %s\n", hello (), greet ());
  return 0;
}
