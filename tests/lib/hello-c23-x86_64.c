#include <inttypes.h>
#include <stdio.h>

static_assert (sizeof (long long) == 8);

constexpr int answer = 42;
enum width : unsigned char { narrow = 200 };

volatile __int128 numerator = (__int128) 0x7fff << 64 | 0xffffffffffffffff;
volatile __int128 denominator = -0x10000;
volatile unsigned _BitInt(256) left = 0xffffffffffffffffffffffffffffffffuwb;
volatile unsigned _BitInt(256) right = 0x10000uwb;

[[nodiscard]] static int
twice (int n)
{
  return n + n;
}

int
main (void)
{
  typeof (answer) copy = answer;
  int *nothing = nullptr;
  bool yes = true;
  __int128 n = numerator, d = denominator;
  unsigned _BitInt(256) product = left * right;

  printf ("hello from gcc %d.%d.%d, C %ld\n", __GNUC__, __GNUC_MINOR__, __GNUC_PATCHLEVEL__, __STDC_VERSION__);
  printf ("MinGW-w64 %s for the C library 0x%x\n", __MINGW64_VERSION_STR, __MSVCRT_VERSION__);
  printf ("constexpr %d, typeof %d, twice %d, nullptr %d, bool %d, enum %d of size %d\n", answer, copy, twice (copy), nothing == NULL, yes, narrow, (int) sizeof (enum width));
  printf ("pointer %d, long %d, long long %d, long double %d bytes\n", (int) sizeof (void *), (int) sizeof (long), (int) sizeof (long long), (int) sizeof (long double));
  printf ("%" PRId64 " remainder %" PRId64 "\n", (int64_t) (n / d), (int64_t) (n % d));
  printf ("0x%" PRIx64 "%016" PRIx64 "%016" PRIx64 "\n", (uint64_t) (product >> 128), (uint64_t) (product >> 64), (uint64_t) product);
  return 0;
}
