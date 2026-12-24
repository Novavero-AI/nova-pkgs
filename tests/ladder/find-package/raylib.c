/* Reads a red and a blue pixel from a PPM image, a format raylib leaves out by
   default, turns the image a quarter round and takes the length of a vector,
   none of which needs a window.  */
#include <raylib.h>
#include <raymath.h>
#include <stdio.h>

int
main (void)
{
  static const unsigned char ppm[] = "P6 2 1 255\n\xff\x00\x00\x00\x00\xff";
  Image image;
  Color below;

  SetTraceLogLevel (LOG_NONE);
  image = LoadImageFromMemory (".ppm", ppm, sizeof ppm - 1);
  if (image.data == NULL)
    return 1;
  ImageRotateCW (&image);
  below = GetImageColor (image, 0, 1);
  printf ("raylib %s, %dx%d, blue %d, length %.0f\n", RAYLIB_VERSION, image.width, image.height,
          below.b, Vector2Length ((Vector2) { 3, 4 }));
  UnloadImage (image);
  return 0;
}
