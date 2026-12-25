/* locale.h -- the UCRT's, with setlocale renamed to w32_setlocale, which
   records the locale that results, so that a copy of the shell that fork
   makes can set it (fork.c says how). */

#include_next <locale.h>

#ifndef BASH_W32_LOCALE_H
#define BASH_W32_LOCALE_H

extern char *w32_setlocale (int, const char *);

#define setlocale(category, locale)	w32_setlocale (category, locale)

#endif /* BASH_W32_LOCALE_H */
