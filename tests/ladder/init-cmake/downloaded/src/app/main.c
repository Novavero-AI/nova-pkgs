#include <cJSON.h>
#include <lz4.h>
#include <stdio.h>
#include <words.h>
#include <zlib.h>

int main (void) {
  printf("%s %s %s %s\n", cJSON_Version(), zlibVersion(), LZ4_VERSION_STRING, WORDS);
  return 0;
}
