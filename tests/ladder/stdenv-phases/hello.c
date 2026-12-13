#include <stdio.h>

int main(void) {
  puts("hello from a build run by the stdenv's phases");
  puts("configured for " BUILD);
  return 0;
}
