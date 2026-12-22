/* Compresses a string with zlib1.dll and gets it back.  */
#include <stdio.h>
#include <string.h>
#include <zlib.h>

int
main (void)
{
  const char text[] = "zlib zlib zlib zlib zlib zlib zlib";
  unsigned char packed[128];
  char back[sizeof text];
  uLongf packed_size = sizeof packed, back_size = sizeof back;

  if (compress (packed, &packed_size, (const Bytef *) text, sizeof text) != Z_OK
      || packed_size >= sizeof text
      || uncompress ((Bytef *) back, &back_size, packed, packed_size) != Z_OK
      || strcmp (back, text) != 0)
    return 1;
  printf ("zlib %s, built for %s\n", zlibVersion (), ZLIB_VERSION);
  return 0;
}
