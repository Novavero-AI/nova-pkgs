/* stdlib.h -- MinGW-w64's, with mkstemp renamed to w32_mkstemp, which makes a
   file that can be unlinked while it is open (io.c says how). */

#include_next <stdlib.h>

#ifndef BASH_W32_STDLIB_H
#define BASH_W32_STDLIB_H

#include <w32compat.h>

#define mkstemp(t)	w32_mkstemp (t)

#endif
