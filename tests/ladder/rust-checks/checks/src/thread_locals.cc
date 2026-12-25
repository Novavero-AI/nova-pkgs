/* Compiled by the cc crate from the build script, with the C++ compiler and
   flags buildRustPackage gives it, and linked into the program.  Each thread
   that counts a call has a counter of its own, which is destroyed as the
   thread ends. */
static int destroyed;

struct Counter {
  int calls = 0;
  ~Counter() { ++destroyed; }
};

static thread_local Counter counter;

extern "C" int checks_count_call() { return ++counter.calls; }

extern "C" int checks_counters_destroyed() { return destroyed; }
