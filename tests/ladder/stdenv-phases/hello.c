#include <stdio.h>

extern const char build[];

int main(void) {
  puts("hello from a build run by the stdenv's phases");
  printf("configured for %s\n", build);
  return 0;
}
