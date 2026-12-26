/* Asks each library its version, which gcc links from its static library.  */
#include <brotli/decode.h>
#include <brotli/encode.h>
#include <bzlib.h>
#include <cjson/cJSON.h>
#include <libdeflate.h>
#include <lz4.h>
#include <lzma.h>
#include <png.h>
#include <sqlite3.h>
#include <stdio.h>
#include <zlib.h>
#include <zstd.h>

int
main (void)
{
  struct libdeflate_compressor *compressor = libdeflate_alloc_compressor (6);

  if (compressor == NULL || BrotliDecoderVersion () != BrotliEncoderVersion ())
    return 1;
  libdeflate_free_compressor (compressor);
  printf ("brotli %x, bzip2 %s, cJSON %s, ", (unsigned) BrotliDecoderVersion (),
          BZ2_bzlibVersion (), cJSON_Version ());
  printf ("libpng %s, lz4 %s, sqlite %s, ", png_get_libpng_ver (NULL), LZ4_versionString (),
          sqlite3_libversion ());
  printf ("xz %s, zlib %s, zstd %s\n", lzma_version_string (), zlibVersion (), ZSTD_versionString ());
  return 0;
}
