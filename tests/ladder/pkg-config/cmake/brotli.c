/* Compresses a string with libbrotlienc.dll and gets it back with
   libbrotlidec.dll, which both import libbrotlicommon.dll.  */
#include <brotli/decode.h>
#include <brotli/encode.h>
#include <stdio.h>
#include <string.h>

int
main (void)
{
  const char text[] = "brotli brotli brotli brotli brotli";
  uint8_t packed[128], back[sizeof text];
  size_t packed_size = sizeof packed, back_size = sizeof back;
  uint32_t version = BrotliDecoderVersion ();

  if (!BrotliEncoderCompress (BROTLI_DEFAULT_QUALITY, BROTLI_DEFAULT_WINDOW, BROTLI_MODE_TEXT,
                              sizeof text, (const uint8_t *) text, &packed_size, packed)
      || BrotliDecoderDecompress (packed_size, packed, &back_size, back) != BROTLI_DECODER_RESULT_SUCCESS
      || strcmp ((const char *) back, text) != 0)
    return 1;
  printf ("brotli %u.%u.%u\n", (unsigned) (version >> 24), (unsigned) (version >> 12 & 0xfff),
          (unsigned) (version & 0xfff));
  return 0;
}
