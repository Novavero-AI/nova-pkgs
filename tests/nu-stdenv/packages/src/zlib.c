#include <stdio.h>
#include <string.h>
#include <zlib.h>

int main(void) {
  unsigned char in[1000], packed[2000], out[1000];
  uLongf packedSize = sizeof packed, outSize = sizeof out;
  memset(in, 'x', sizeof in);
  if (compress(packed, &packedSize, in, sizeof in) != Z_OK || packedSize >= sizeof in) return 1;
  if (uncompress(out, &outSize, packed, packedSize) != Z_OK || memcmp(in, out, sizeof in)) return 2;
  printf("zlib gives %lu bytes back\n", (unsigned long)outSize);
  return 0;
}
