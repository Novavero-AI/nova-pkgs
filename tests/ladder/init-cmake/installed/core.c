#include <lz4.h>

int core(void) { return LZ4_versionNumber() / 10000; }
