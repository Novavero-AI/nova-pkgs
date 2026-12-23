#include <png.h>
#include <stdio.h>
#include <string.h>

int main(void) {
  png_byte in[3 * 2 * 3], out[sizeof in];
  png_image image;
  for (unsigned i = 0; i < sizeof in; i++) in[i] = (png_byte)(i * 14);
  memset(&image, 0, sizeof image);
  image.version = PNG_IMAGE_VERSION;
  image.width = 3;
  image.height = 2;
  image.format = PNG_FORMAT_RGB;
  if (!png_image_write_to_file(&image, "image.png", 0, in, 0, NULL)) return 1;
  memset(&image, 0, sizeof image);
  image.version = PNG_IMAGE_VERSION;
  if (!png_image_begin_read_from_file(&image, "image.png")) return 2;
  image.format = PNG_FORMAT_RGB;
  if (!png_image_finish_read(&image, NULL, out, 0, NULL) || memcmp(in, out, sizeof in)) return 3;
  printf("libpng gives a %ux%u image back\n", (unsigned)image.width, (unsigned)image.height);
  return 0;
}
