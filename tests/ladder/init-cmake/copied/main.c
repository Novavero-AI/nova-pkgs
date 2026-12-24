#include <stdio.h>
#include <zlib.h>

const char *words(void);
const char *voice(void);

int main(void) {
  printf("%s %s, zlib %s\n", words(), voice(), zlibVersion());
  return 0;
}
