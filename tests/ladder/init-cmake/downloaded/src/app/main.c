#include <cJSON.h>
#include <stdio.h>
#include <words.h>
#include <zlib.h>

int main (void) {
  printf("%s %s %s\n", cJSON_Version(), zlibVersion(), WORDS);
  return 0;
}
