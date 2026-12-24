/* Compiled by the cc crate from the build script, with the C compiler and
   flags buildRustPackage gives it, and linked into the program, which prints
   what it returns: the width of a pointer as the C compiler sees the
   target. */
#include <pthread.h>
#include <sched.h>

unsigned int checks_pointer_bits(void) { return (unsigned int)(sizeof(void *) * 8); }

/* pthread.h and sched.h are winpthreads', which crates that compile C count
   on.  Whether the thread the program runs on can yield to another and is
   itself afterwards. */
int checks_pthreads(void) {
  pthread_t self = pthread_self();
  return sched_yield() == 0 && pthread_equal(self, pthread_self());
}
