/* Asks for answers that a C library from before C99 gives wrongly, and for two
   that the x87 of ARM64 Windows does, and writes a line for each: "right", or
   what it gave.  strtod, printf and scanf are MinGW-w64's own, which its
   headers put in the place of the C library's, and the others the C library's.
   An answer of the floating-point functions is right within one unit in the
   last place, since the library takes another path on a processor with no FMA.
   Every argument is read at run time, so that none of the answers is the
   compiler's.  */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

/* How many doubles lie between two of one sign.  */
static int64_t
apart (double a, double b)
{
  int64_t x, y;

  memcpy (&x, &a, sizeof x);
  memcpy (&y, &b, sizeof y);
  return x > y ? x - y : y - x;
}

static void
number (const char *what, double got, double right)
{
  if (apart (got, right) <= 1)
    printf ("%s: right\n", what);
  else
    printf ("%s: %.17g, not %.17g\n", what, got, right);
}

static void
date (const char *format, const struct tm *when, const char *right)
{
  char got[64] = "";

  strftime (got, sizeof got, format, when);
  if (strcmp (got, right) == 0)
    printf ("strftime %s: right\n", format);
  else
    printf ("strftime %s: [%s], not [%s]\n", format, got, right);
}

int
main (void)
{
  /* The first of January 2027, a Friday, is in the last week of 2026.  */
  struct tm when = { .tm_year = 127, .tm_mday = 1, .tm_hour = 16, .tm_min = 5, .tm_sec = 6 };
  volatile double ten = 10, base = 1.0001, large = 1e22;
  volatile double x = 1.1, y = 10.1, z = 0.1;
  volatile double three = 3, seven = 7, far = 0x1p64, power = 1e19;
  volatile long double wide = 1.25L;
  long double read = 0;
  char text[64];
  int off = 0;

  printf ("strtod nan: %s\n", isnan (strtod ("nan", NULL)) ? "right" : "a number");
  printf ("strtod inf: %s\n", isinf (strtod ("inf", NULL)) ? "right" : "finite");
  number ("strtod 0x1p3", strtod ("0x1p3", NULL), 8);

  _putenv ("TZ=EST5EDT");
  _tzset ();
  mktime (&when);
  date ("%F %T", &when, "2027-01-01 16:05:06");
  date ("%G-W%V-%u", &when, "2026-W53-5");
  date ("%z", &when, "-0500");

  number ("pow (1.0001, 10000)", pow (base, 10000), 2.7181459268249255);
  for (int k = -307; k <= 308; k++)
    {
      snprintf (text, sizeof text, "1e%d", k);
      if (apart (pow (ten, k), strtod (text, NULL)) > 1)
        off++;
    }
  printf ("pow (10, k): %d of 616 off by more than one unit\n", off);
  number ("sin (1e22)", sin (large), -0.85220084976718880);
  number ("cos (1e22)", cos (large), 0.52321478539513899);
  /* A product rounded before the sum gives the double below.  */
  printf ("fma: %s\n", fma (x, y, z) == 0x1.66b851eb851ecp+3 ? "right" : "rounded twice");

  /* The x87's instructions for these are wrong in an x86_64 program on ARM64
     Windows, where the operands' exponents are this far apart.  */
  number ("fmod (0x1p64, 3)", fmod (far, three), 1);
  number ("remainder (1e19, 7)", remainder (power, seven), 3);

  /* GCC's long double has 80 bits, and Visual C++'s is a double.  */
  snprintf (text, sizeof text, "%Lf", wide);
  printf ("printf %%Lf: %s\n", strcmp (text, "1.250000") == 0 ? "right" : text);
  sscanf ("1.25", "%Lf", &read);
  printf ("scanf %%Lf: %s\n", read == wide ? "right" : "another number");
  return 0;
}
