/* Calls libpng16.dll, which imports zlib1.dll.  zlib.h is found by the include
   directory of zlib, which libpng.pc requires for itself alone: its library is
   not linked here, so the version is the header's.  */
#include <png.h>
#include <stdio.h>
#include <zlib.h>

int
main (void)
{
  png_structp png = png_create_write_struct (PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);

  if (png == NULL || png_access_version_number () != PNG_LIBPNG_VER)
    return 1;
  png_destroy_write_struct (&png, NULL);
  printf ("libpng %s, built for zlib %s\n", png_get_libpng_ver (NULL), ZLIB_VERSION);
  return 0;
}
