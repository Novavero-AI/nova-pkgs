#include <libdeflate.h>
#include <stdio.h>
#include <string.h>

int main(void) {
  unsigned char in[1000], packed[2000], out[1000];
  size_t outSize = 0;
  memset(in, 'x', sizeof in);
  struct libdeflate_compressor *c = libdeflate_alloc_compressor(6);
  struct libdeflate_decompressor *d = libdeflate_alloc_decompressor();
  size_t packedSize = libdeflate_deflate_compress(c, in, sizeof in, packed, sizeof packed);
  if (packedSize == 0 || packedSize >= sizeof in) return 1;
  if (libdeflate_deflate_decompress(d, packed, packedSize, out, sizeof out, &outSize) != LIBDEFLATE_SUCCESS) return 2;
  if (memcmp(in, out, sizeof in)) return 3;
  printf("libdeflate gives %lu bytes back\n", (unsigned long)outSize);
  return 0;
}
