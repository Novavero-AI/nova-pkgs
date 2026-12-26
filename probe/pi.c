#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

double sinpi (double); double cospi (double); double tanpi (double);
float sinpif (float); float cospif (float); float tanpif (float);

static void split(double v, uint64_t *m, int *e) {
  uint64_t b;
  memcpy(&b, &v, 8);
  b &= ~(1ull << 63);
  int be = (int)(b >> 52);
  uint64_t f = b & ((1ull << 52) - 1);
  *m = be ? f | (1ull << 52) : f;
  *e = be ? be - 1075 : -1074;
}

/* The exact remainder, in whole numbers only, so that no floating point unit
 * has a say in it. */
static double exact(double x, double y) {
  uint64_t mx, my, b, sign;
  int ex, ey;
  memcpy(&sign, &x, 8);
  sign &= 1ull << 63;
  split(x, &mx, &ex);
  split(y, &my, &ey);
  if (ex < ey || (ex == ey && mx < my)) return x;
  uint64_t r = mx % my;
  for (; ex > ey; ex--) {
    r <<= 1;
    if (r >= my) r -= my;
  }
  if (r == 0) b = 0;
  else {
    while (r < (1ull << 52) && ey > -1074) { r <<= 1; ey--; }
    b = r < (1ull << 52) ? r : ((uint64_t)(ey + 1075) << 52) | (r & ((1ull << 52) - 1));
  }
  b |= sign;
  double out;
  memcpy(&out, &b, 8);
  return out;
}

static uint64_t state = 88172645463325252ull;
static uint64_t next (void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }
/* A number between 2^low and 2^high, of either sign. */
static double any (int low, int high) {
  double m = 1 + (double)(next () >> 12) / 4503599627370496.0;
  int e = low + (int)(next () % (uint64_t)(high - low));
  return ldexp (next () & 1 ? -m : m, e);
}
static int same (double got, double want) { return got == want ? 1 : fabs (got - want) <= 1e-12 * (1 + fabs (want)); }
static int samef (double got, double want) { return fabs (got - want) <= 1e-5 * (1 + fabs (want)); }

int main (void) {
  const double pi = 3.14159265358979323846;
  static const int range[][2] = { { -10, 1 }, { 1, 10 }, { 10, 30 }, { 30, 52 }, { 52, 200 } };
  for (int k = 0; k < 5; k++) {
    int bad[6] = { 0 }, n = 20000;
    double shown = 0, gave = 0;
    for (int i = 0; i < n; i++) {
      volatile double x = any (range[k][0], range[k][1]);
      double r = exact (x, 2.0);
      if (r > 1) r -= 2;
      if (r < -1) r += 2;
      double s = sin (pi * r), c = cos (pi * r);
      double got = sinpi (x);
      if (!same (got, s)) { bad[0]++; shown = x; gave = got; }
      bad[1] += !same (cospi (x), c);
      if (fabs (c) > 1e-3) bad[2] += !(fabs (tanpi (x) - s / c) <= 1e-9 * (1 + fabs (s / c)));
      volatile float f = (float) x;
      r = exact (f, 2.0);
      if (r > 1) r -= 2;
      if (r < -1) r += 2;
      s = sin (pi * r); c = cos (pi * r);
      bad[3] += !samef (sinpif (f), s);
      bad[4] += !samef (cospif (f), c);
      if (fabs (c) > 1e-1) bad[5] += !(fabs (tanpif (f) - s / c) <= 1e-3 * (1 + fabs (s / c)));
    }
    printf ("2^%d to 2^%d, wrong of %d: sinpi %d, cospi %d, tanpi %d, sinpif %d, cospif %d, tanpif %d; such as sinpi (%.17g) = %.17g\n",
            range[k][0], range[k][1], n, bad[0], bad[1], bad[2], bad[3], bad[4], bad[5], shown, gave);
  }
  int bad = 0, badf = 0, n = 100000;
  for (int i = 0; i < n; i++) {
    volatile double x = any (-60, 60), y = any (-60, 60);
    bad += fmod (x, y) != exact (x, y);
    volatile float f = (float) x, g = (float) y;
    badf += fmodf (f, g) != (float) exact (f, g);
  }
  printf ("fmod wrong of %d: %d, fmodf %d\n", n, bad, badf);
  return 0;
}
