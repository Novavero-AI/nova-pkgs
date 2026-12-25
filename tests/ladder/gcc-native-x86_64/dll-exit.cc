/* A C++ DLL that has used a thread_local, thrown an exception and written to
   cout by the time its program exits.  The three together have the C++
   library in the DLL read thread-local storage after the runtime has freed
   it.  Linked with --wrap=free, the DLL frees through __wrap_free, which
   overwrites the memory, so a read of it cannot go well by chance.  */
#include <iostream>
#include <malloc.h>
#include <stdexcept>
#include <string.h>

/* An address that no program can read, in each eight bytes.  */
static const int unreadable = 0xDD;

static thread_local int calls;

/* The memory is left allocated, so that nothing else writes to it.  */
extern "C" void
__wrap_free (void *memory)
{
  if (memory)
    memset (memory, unreadable, _msize (memory));
}

extern "C" __declspec (dllexport) int
called ()
{
  try
    {
      ++calls;
      throw std::runtime_error ("a call");
    }
  catch (const std::exception &call)
    {
      std::cout << "the DLL has caught " << call.what () << "\n";
    }
  return calls;
}
