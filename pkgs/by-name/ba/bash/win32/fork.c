/* fork.c -- fork for bash on MinGW-w64 and the UCRT.

   Windows has no fork, so a copy of the shell is made by starting the
   shell's program again and having the new process take the parent's
   memory: its .data and .bss, bash's heap and the shell's stack, each read
   from the parent into the same addresses, so that every pointer in them
   stays valid.  The new process then returns from fork with 0, to the code
   that called it, on the stack it has read.

   The addresses agree because Windows maps the program, which is linked
   with address randomisation, at the one base it picked for it in every
   process while one has it mapped, and because the heap and the stack are
   one region, which every process that runs the shell reserves at a fixed
   address and which a copy moves to its parent's where that address was
   taken.  main.c puts the shell on the region's stack.  fork answers ENOSYS
   from any other stack, as it does in a program built with this library
   alone, such as one of configure's tests.

   The copy pulls the memory and the parent writes none: from CreateProcess
   until the copy says it has finished reading, the parent changes nothing
   the copy reads.  It calls no malloc or free in between and keeps its own
   state, such as its table of children, in the no-copy section.

   What the UCRT and Windows keep for a process is not memory the copy can
   read.  fork flushes the stdio buffers before the copy starts, passes the
   descriptors as w32_spawnve does, and records the locale and umask that
   bash sets so that the copy sets them again, as it does the signal
   handlers and the environment its C runtime holds.  Handles a program
   holds that are not descriptors, and memory the UCRT allocates, such as a
   FILE from fopen, do not reach the copy. */

#include <errno.h>
#include <locale.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
/* Leaves out winsock, whose gethostname takes an int length. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <sys/stat.h>
#include <unistd.h>

#include "port.h"

#undef setlocale

/* The environment variable that makes a new process the copy of its parent.
   Its value is four hexadecimal numbers, each ended by `;': the event the
   copy sets when it has read the parent's memory, a handle to the parent,
   the address of the region and the address of the image.  The copy takes
   the variable out of its environment before the shell reads it, and a
   variable and not an argument carries the request so that no command line
   a user types can be taken for one. */
#define FORK_REQUEST_VARIABLE "W32_FORK_REQUEST"

#define WIDEN_(text) L##text
#define WIDEN(text) WIDEN_ (text)

/* The characters of the program's path that fork passes, of the command line
   it makes, the path in quotes, and of the request: four numbers of at most
   16 digits and a `;' each. */
#define FORK_PATH_CHARS (MAX_PATH * 4)
#define FORK_COMMAND_CHARS (FORK_PATH_CHARS + 3)
#define FORK_REQUEST_CHARS (4 * 17 + 1)

/* The children one call of fork starts before it gives up.  A child that
   finds its address space differs from its parent's exits at once, and
   another may find the address free. */
#define FORK_ATTEMPTS 3

/* How long fork waits for a copy to read the parent's memory, in
   milliseconds.  A copy that has not finished by then is stopped, so a
   build that has lost a process fails and does not wait for ever. */
#define FORK_WAIT_MS 60000

/* ReadProcessMemory copies at most this many bytes in one call. */
#define FORK_COPY_CHUNK_BYTES ((SIZE_T) 32 << 20)

/* The words __builtin_setjmp keeps in its buffer. */
#define FORK_JMPBUF_WORDS 5

/* What a child that cannot become its parent's copy exits with, above the
   Windows error codes (those are below 0x10000), which a child whose Windows
   call fails exits with instead. */
#define FORK_EXIT_ADDRESS_TAKEN 0x464B0001u
#define FORK_EXIT_FAILED 0x464B0002u

/* Where the last copy that failed stopped; port.h says what it holds. */
DWORD w32_fork_failure W32_NO_COPY;

/* ---------------------------------------------------------------------- */
/* The shell region                                                       */
/* ---------------------------------------------------------------------- */

/* Where the region is, and how much of its heap is committed.  A copy reads
   both from its parent. */
static struct shell_region
{
  char *base;
  SIZE_T heap_committed;
} region;

/* Reserve the region at AT, or anywhere for 0.  Returns where it is, or 0. */
static char *
reserve_region (char *at)
{
  return VirtualAlloc (at, SHELL_REGION_BYTES, MEM_RESERVE, PAGE_NOACCESS);
}

char *
w32_shell_heap (SIZE_T *size)
{
  if (region.base == 0)
    {
      region.base = reserve_region (SHELL_PREFERRED_BASE);
      if (region.base == 0)
	region.base = reserve_region (0);
      if (region.base == 0)
	return 0;
    }
  *size = SHELL_HEAP_BYTES;
  return region.base + SHELL_GUARD_BYTES + SHELL_STACK_BYTES;
}

int
w32_shell_heap_commit (SIZE_T bytes)
{
  char *heap;
  SIZE_T page, want;

  heap = region.base + SHELL_GUARD_BYTES + SHELL_STACK_BYTES;
  page = (SIZE_T) getpagesize ();
  want = (bytes + page - 1) / page * page;
  if (want > region.heap_committed)
    {
      if (VirtualAlloc (heap + region.heap_committed, want - region.heap_committed,
			MEM_COMMIT, PAGE_READWRITE) == 0)
	{
	  errno = ENOMEM;
	  return -1;
	}
    }
  else if (want < region.heap_committed)
    {
      if (!VirtualFree (heap + want, region.heap_committed - want, MEM_DECOMMIT))
	{
	  errno = ENOMEM;
	  return -1;
	}
    }
  region.heap_committed = want;
  return 0;
}

/* The stack ends where the heap begins. */
int
w32_shell_stack (char **low, char **high)
{
  SIZE_T heap_size;

  *high = w32_shell_heap (&heap_size);
  if (*high == 0)
    {
      errno = ENOMEM;
      return -1;
    }
  *low = *high - SHELL_STACK_BYTES;
  if (VirtualAlloc (*low, SHELL_STACK_BYTES, MEM_COMMIT, PAGE_READWRITE) == 0)
    {
      errno = ENOMEM;
      return -1;
    }
  return 0;
}

/* NT_TIB's StackBase and StackLimit are the bounds Windows holds a thread's
   stack to: the exception dispatcher and RtlUnwindEx, which the UCRT's
   longjmp runs, reject a frame outside them.  winnt.h declares them, and a
   thread that runs on a stack of its own, as a fiber does, sets them to
   that stack's.  The TEB's DeallocationStack, which no header declares, is
   left naming the stack Windows gave the thread, the allocation Windows
   frees when the thread ends, so that Windows never frees the region.  The
   growth of a stack through guard pages, which it also bounds, does not
   arise: the shell stack is committed in full, and below it is the
   region's unmapped guard, where an overflow faults.

   The same bounds end the dispatcher's walk up the stack: a frame outside
   them, such as main's on Windows' own stack, makes the exception fatal
   with its raw status.  A handler runs only if a frame on the shell stack
   registers it, which main.c does for the shell. */
void
w32_adopt_stack (char *low, char *high)
{
  PNT_TIB tib;

  tib = (PNT_TIB) NtCurrentTeb ();
  tib->StackLimit = low;
  tib->StackBase = high;
}

/* Whether the running code is on the shell stack. */
static int
on_shell_stack (void)
{
  uintptr_t here, low;

  if (region.base == 0)
    return 0;
  here = (uintptr_t) __builtin_frame_address (0);
  low = (uintptr_t) region.base + SHELL_GUARD_BYTES;
  return here >= low && here < low + SHELL_STACK_BYTES;
}

/* Whether P is in the region. */
static int
in_region (const void *p)
{
  return region.base != 0 && (const char *) p >= region.base
    && (const char *) p < region.base + SHELL_REGION_BYTES;
}

/* ---------------------------------------------------------------------- */
/* What the UCRT keeps for the process                                    */
/* ---------------------------------------------------------------------- */

/* The longest string the UCRT's setlocale gives for the locale of all
   categories: five names, each with a language, a country and a code page. */
#define LOCALE_NAME_BYTES 1024

/* The locale and umask bash has set, which a copy sets again.  An empty
   name is the C locale every process starts in. */
static char locale_name[LOCALE_NAME_BYTES];
static int umask_value;

/* The locale of the environment, which is C where it names none.  bash sets
   a category that has a variable of its own itself. */
static const char *
environment_locale (void)
{
  const char *name;

  name = getenv ("LC_ALL");
  if (name == 0 || *name == '\0')
    name = getenv ("LANG");
  return name != 0 && *name != '\0' ? name : "C";
}

/* setlocale, which records the locale that results, so that a copy can set
   it: the UCRT keeps it in its own memory, which a copy does not take.  An
   empty name is the environment's locale, as POSIX has it.  The UCRT takes
   the user's region from Windows' settings instead, with which the decimal
   point and the characters of a script would differ between machines.  Where
   it does not know the name in the environment, the answer is C: bash reads
   the answer to an empty name without a look at whether there is one.  POSIX
   is C's other name, which it does not know either. */
char *
w32_setlocale (int category, const char *locale)
{
  const char *current;

  if (locale != 0 && *locale == '\0')
    {
      locale = environment_locale ();
      if (setlocale (category, locale) == 0)
	locale = "C";
    }
  else if (locale != 0 && strcmp (locale, "POSIX") == 0)
    locale = "C";
  if (locale != 0)
    {
      if (setlocale (category, locale) == 0)
	return 0;
      current = setlocale (LC_ALL, 0);
      if (current != 0 && strlen (current) < sizeof (locale_name))
	strcpy (locale_name, current);
      else
	locale_name[0] = '\0';
    }

  /* A call of setlocale can free the name that the call before it gave, so
     the answer is the last call's. */
  return setlocale (category, 0);
}

/* umask, which records the mask for the same reason. */
int
w32_umask (int mask)
{
  umask_value = mask;
  return _umask (mask);
}

/* ---------------------------------------------------------------------- */
/* The parent                                                             */
/* ---------------------------------------------------------------------- */

/* What fork leaves for the copy to read from the parent's memory. */
static struct fork_state
{
  /* Where the copy resumes: __builtin_setjmp's buffer, which saves only the
     frame, the stack pointer and the address to resume at, so that the copy
     can jump to it from another stack.  The registers a function must
     keep for its caller are saved in the frame of the function that calls
     it, which the copy reads with the rest of the stack. */
  void *resume[FORK_JMPBUF_WORDS];
  /* The lowest address of the stack that the copy reads, up to the stack's
     end. */
  char *stack_low;
  /* The address of the image the copy must find itself loaded at. */
  const void *image_base;
  /* The UCRT's _environ when fork was called. */
  char **environment;
} fork_state;

/* How a child that was started comes out. */
enum copy_result
{
  COPY_MADE,
  COPY_RETRY,
  COPY_FAILED
};

/* Close a handle this file made.  Closing fails only for a handle that is
   not open, which these never are, so there is nothing to recover and the
   result is dropped. */
static void
close_handle (HANDLE handle)
{
  (void) CloseHandle (handle);
}

/* The errno of a copy that cannot be made for Windows error or exit code
   CODE, one of the two POSIX gives fork: ENOMEM where the system is out of
   memory or commit, and EAGAIN, which bash's callers retry, otherwise. */
static int
fork_errno (DWORD code)
{
  if (code == ERROR_NOT_ENOUGH_MEMORY || code == ERROR_OUTOFMEMORY
      || code == ERROR_COMMITMENT_LIMIT)
    return ENOMEM;
  return EAGAIN;
}

/* OUT with VALUE in hexadecimal and a `;' added; returns the end. */
static wchar_t *
put_hex (wchar_t *out, uintptr_t value)
{
  wchar_t digits[2 * sizeof (value)];
  int n;

  n = 0;
  do
    {
      digits[n++] = L"0123456789abcdef"[value & 0xf];
      value >>= 4;
    }
  while (value != 0);
  while (n > 0)
    *out++ = digits[--n];
  *out++ = L';';
  return out;
}

/* The command line of a copy: this program, in quotes.  Returns 0, or -1
   where the program's path is too long to pass. */
static int
build_command (wchar_t *command)
{
  DWORD length;

  command[0] = L'"';
  length = GetModuleFileNameW (0, command + 1, FORK_PATH_CHARS);
  if (length == 0 || length >= FORK_PATH_CHARS)
    return -1;
  command[1 + length] = L'"';
  command[2 + length] = L'\0';
  return 0;
}

/* The value of the request that a copy finds its parent by. */
static void
build_request (wchar_t *request, HANDLE done, HANDLE parent)
{
  wchar_t *end;

  end = put_hex (request, (uintptr_t) done);
  end = put_hex (end, (uintptr_t) parent);
  end = put_hex (end, (uintptr_t) region.base);
  end = put_hex (end, (uintptr_t) fork_state.image_base);
  *end = L'\0';
}

/* Start one child and wait until it has read the parent's memory, or has
   exited, or has taken too long.  Between CreateProcess and the event this
   writes only locals and the no-copy section. */
static enum copy_result
create_copy (wchar_t *command, const struct launch *launch, HANDLE done, pid_t *pid)
{
  STARTUPINFOEXW si;
  PROCESS_INFORMATION pi;
  HANDLE waited[2];
  DWORD reason, code;

  memset (&si, 0, sizeof (si));
  si.StartupInfo.cb = sizeof (si);
  si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
  si.StartupInfo.hStdInput = launch->standard[0];
  si.StartupInfo.hStdOutput = launch->standard[1];
  si.StartupInfo.hStdError = launch->standard[2];
  si.StartupInfo.cbReserved2 = launch->reserved_bytes;
  si.StartupInfo.lpReserved2 = (LPBYTE) launch->reserved;
  si.lpAttributeList = launch->attribute_list;

  if (!CreateProcessW (0, command, 0, 0, TRUE, EXTENDED_STARTUPINFO_PRESENT, 0, 0,
		       &si.StartupInfo, &pi))
    {
      errno = fork_errno (GetLastError ());
      return COPY_FAILED;
    }
  close_handle (pi.hThread);

  /* The event is first, so that a copy that has read everything and then
     exited is a copy made. */
  waited[0] = done;
  waited[1] = pi.hProcess;
  reason = WaitForMultipleObjects (2, waited, FALSE, FORK_WAIT_MS);
  if (reason == WAIT_OBJECT_0)
    {
      w32_child_add (pi.dwProcessId, pi.hProcess);
      *pid = (pid_t) pi.dwProcessId;
      return COPY_MADE;
    }
  if (reason == WAIT_OBJECT_0 + 1)
    {
      if (!GetExitCodeProcess (pi.hProcess, &code))
	code = FORK_EXIT_FAILED;
      w32_fork_failure = code;
      close_handle (pi.hProcess);
      if (code == FORK_EXIT_ADDRESS_TAKEN)
	return COPY_RETRY;
      errno = fork_errno (code);
      return COPY_FAILED;
    }

  /* The wait timed out or failed.  The child is ended before this returns,
     so that it reads nothing of the memory the parent goes on to change. */
  w32_fork_failure = reason;
  if (TerminateProcess (pi.hProcess, FORK_EXIT_FAILED))
    WaitForSingleObject (pi.hProcess, INFINITE);
  close_handle (pi.hProcess);
  errno = EAGAIN;
  return COPY_FAILED;
}

/* The pid of a copy made from COMMAND, or -1 with errno set.  Where every
   attempt ends with the address space taken, the answer is ENOMEM: the
   caller cannot wait for an address to come free, and bash retries only
   EAGAIN, sleeping between tries at each place it forks. */
static pid_t
run_attempts (wchar_t *command, const struct launch *launch, HANDLE done)
{
  pid_t pid;
  int attempt;

  for (attempt = 0; attempt < FORK_ATTEMPTS; attempt++)
    switch (create_copy (command, launch, done, &pid))
      {
      case COPY_MADE:
	return pid;
      case COPY_RETRY:
	break;
      case COPY_FAILED:
	return -1;
      }
  errno = ENOMEM;
  return -1;
}

/* Start a copy: put the request in the environment, which the copy inherits,
   and take it out again once the copy exists.  Returns its pid, or -1 with
   errno set. */
static pid_t
start_copy (HANDLE done, HANDLE parent)
{
  struct launch launch;
  wchar_t command[FORK_COMMAND_CHARS], request[FORK_REQUEST_CHARS];
  HANDLE extra[LAUNCH_EXTRA_HANDLES];
  pid_t pid;

  extra[0] = done;
  extra[1] = parent;
  if (w32_launch_open (&launch, LAUNCH_FORK, 0, 0, extra, LAUNCH_EXTRA_HANDLES) != 0)
    {
      errno = errno == ENOMEM ? ENOMEM : EAGAIN;
      return -1;
    }

  /* A path too long to pass is a limit that waiting does not lift, so it is
     ENOMEM, as an address that is never free is. */
  pid = -1;
  if (build_command (command) != 0)
    errno = ENOMEM;
  else
    {
      build_request (request, done, parent);
      if (!SetEnvironmentVariableW (WIDEN (FORK_REQUEST_VARIABLE), request))
	errno = fork_errno (GetLastError ());
      else
	{
	  pid = run_attempts (command, &launch, done);

	  /* The variable fails to go only if something else removed it.  A
	     value left behind reaches no program, which is started with an
	     environment of its own, and the next fork replaces it. */
	  (void) SetEnvironmentVariableW (WIDEN (FORK_REQUEST_VARIABLE), 0);
	}
    }
  w32_launch_close (&launch);
  return pid;
}

/* The parent's side of fork, called from the function that holds the
   resume point.  That function's frame, and every frame above it, is what
   the copy reads, so the copy reads the stack from this function's frame
   address, which is below them all.  The copy resumes in the caller and
   never returns into this function, so whatever it reads of this function's
   own frame, and whatever the parent writes there meanwhile, is not used. */
static pid_t __attribute__ ((noinline))
fork_parent (void)
{
  SECURITY_ATTRIBUTES inheritable = { sizeof (inheritable), 0, TRUE };
  HANDLE done, parent;
  pid_t pid;

  if (w32_children_full ())
    {
      errno = EAGAIN;
      return -1;
    }
  fork_state.stack_low = __builtin_frame_address (0);

  /* The event the copy sets when it has read the parent's memory, and what
     it reads that memory through. */
  done = CreateEventW (&inheritable, FALSE, FALSE, 0);
  if (done == 0)
    {
      errno = fork_errno (GetLastError ());
      return -1;
    }
  if (!DuplicateHandle (GetCurrentProcess (), GetCurrentProcess (), GetCurrentProcess (),
			&parent, PROCESS_VM_READ, TRUE, 0))
    {
      errno = fork_errno (GetLastError ());
      close_handle (done);
      return -1;
    }

  pid = start_copy (done, parent);
  close_handle (parent);
  close_handle (done);
  return pid;
}

/* ---------------------------------------------------------------------- */
/* The copy                                                               */
/* ---------------------------------------------------------------------- */

/* The linker's marks of the memory a copy reads: .data and .bss, which
   leave out the no-copy section after .data. */
extern char __data_start__[], __data_end__[], __bss_start__[], __bss_end__[];

/* The loader's index of the image's thread-local storage, which differs
   between processes and which the copy keeps. */
extern ULONG _tls_index;

/* What the copy is told in its environment. */
struct request
{
  HANDLE done, parent;
  char *region;
  const void *image_base;
};

static __attribute__ ((noreturn)) void
exit_child (DWORD code)
{
  ExitProcess (code);
}

/* End the copy with CODE unless it is 0. */
static void
require (DWORD code)
{
  if (code != 0)
    exit_child (code);
}

/* The hexadecimal number and `;' at *TEXT, which moves past them; 0 where
   there are none. */
static int
parse_number (const char **text, uintptr_t *number)
{
  char *end;

  *number = (uintptr_t) _strtoui64 (*text, &end, 16);
  if (end == *text || *end != ';')
    return 0;
  *text = end + 1;
  return 1;
}

static int
parse_request (const char *text, struct request *request)
{
  uintptr_t done, parent, base, image;

  if (!parse_number (&text, &done) || !parse_number (&text, &parent)
      || !parse_number (&text, &base) || !parse_number (&text, &image)
      || *text != '\0')
    return 0;
  request->done = (HANDLE) done;
  request->parent = (HANDLE) parent;
  request->region = (char *) base;
  request->image_base = (const void *) image;
  return 1;
}

/* Make the shell region this process's the one at BASE, which is where its
   parent's is: the process reserved one of its own when its C runtime
   started, at the preferred address or wherever Windows put it.  Returns 0,
   or the code to exit with. */
static DWORD
claim_region (char *base)
{
  if (region.base == base)
    return 0;
  if (region.base != 0 && !VirtualFree (region.base, 0, MEM_RELEASE))
    return GetLastError ();
  region.base = 0;
  if (reserve_region (base) != base)
    return FORK_EXIT_ADDRESS_TAKEN;
  region.base = base;
  return 0;
}

static DWORD
commit (char *at, SIZE_T bytes)
{
  return VirtualAlloc (at, bytes, MEM_COMMIT, PAGE_READWRITE) ? 0 : GetLastError ();
}

/* Read BYTES of the parent's memory at AT into this process's at AT.
   Returns 0, or the code to exit with. */
static DWORD
copy_from_parent (HANDLE parent, void *at, SIZE_T bytes)
{
  char *next;
  SIZE_T chunk, got;

  next = at;
  while (bytes > 0)
    {
      chunk = bytes < FORK_COPY_CHUNK_BYTES ? bytes : FORK_COPY_CHUNK_BYTES;
      if (!ReadProcessMemory (parent, next, next, chunk, &got))
	return GetLastError ();
      if (got != chunk)
	return FORK_EXIT_FAILED;
      next += chunk;
      bytes -= chunk;
    }
  return 0;
}

/* Take the parent's memory and resume from the parent's fork.  This runs
   on the copy's own stack, with locals and nothing else of its own: once
   .data and .bss are read, every static variable, this file's included, is
   the parent's.  What it needs from the parent after that it reads through
   volatile pointers, because ReadProcessMemory writes those variables where
   the compiler cannot see it. */
static __attribute__ ((noreturn)) void
become_copy (const struct request *request)
{
  const volatile struct fork_state *state;
  const volatile struct shell_region *shell;
  char *stack_low, *stack_high, *heap, *read_from;
  SIZE_T heap_committed;
  ULONG tls_index;

  if ((const void *) GetModuleHandleW (0) != request->image_base)
    exit_child (FORK_EXIT_ADDRESS_TAKEN);
  require (claim_region (request->region));

  stack_low = request->region + SHELL_GUARD_BYTES;
  stack_high = stack_low + SHELL_STACK_BYTES;
  heap = stack_high;

  tls_index = _tls_index;
  require (copy_from_parent (request->parent, __data_start__,
			     (uintptr_t) __data_end__ - (uintptr_t) __data_start__));
  require (copy_from_parent (request->parent, __bss_start__,
			     (uintptr_t) __bss_end__ - (uintptr_t) __bss_start__));
  _tls_index = tls_index;

  state = &fork_state;
  shell = &region;
  read_from = state->stack_low;
  heap_committed = shell->heap_committed;
  if (read_from < stack_low || read_from >= stack_high || heap_committed > SHELL_HEAP_BYTES)
    exit_child (FORK_EXIT_FAILED);

  /* The stack is committed in full, as the parent's is, and read from the
     frame fork was called in up.  The heap is committed as far as the
     parent's break has taken it. */
  require (commit (stack_low, SHELL_STACK_BYTES));
  if (heap_committed != 0)
    require (commit (heap, heap_committed));
  require (copy_from_parent (request->parent, read_from, stack_high - read_from));
  require (copy_from_parent (request->parent, heap, heap_committed));

  /* The parent may write again once it is told, so the parent's memory is
     not read after this. */
  if (!SetEvent (request->done))
    exit_child (GetLastError ());
  close_handle (request->done);
  close_handle (request->parent);

  w32_adopt_stack (stack_low, stack_high);
  __builtin_longjmp (fork_state.resume, 1);
}

void
w32_fork_child (void)
{
  struct request request;
  const char *text;

  /* A value that is not a request is the user's. */
  text = getenv (FORK_REQUEST_VARIABLE);
  if (text == 0 || !parse_request (text, &request))
    return;
  if (_putenv (FORK_REQUEST_VARIABLE "=") != 0)
    exit_child (FORK_EXIT_FAILED);
  become_copy (&request);
}

/* What the copy sets again that is not in the memory it read.  A variable
   of the UCRT's that points into the shell region, as the environment bash
   hands its programs does, points there again; the UCRT's own environment
   serves otherwise. */
static void
after_fork_child (void)
{
  if (in_region (fork_state.environment))
    _environ = fork_state.environment;
  _tzset ();
  w32_signals_reregister ();
  if (locale_name[0] != '\0')
    setlocale (LC_ALL, locale_name);
  _umask (umask_value);
  w32_init ();
}

/* ---------------------------------------------------------------------- */
/* fork                                                                   */
/* ---------------------------------------------------------------------- */

pid_t
w32_fork_expecting (const void *image_base)
{
  pid_t pid;

  if (!on_shell_stack ())
    {
      errno = ENOSYS;
      return -1;
    }
  fflush (0);
  fork_state.image_base = image_base;
  fork_state.environment = _environ;

  /* The copy jumps here, on the stack it has read, as if __builtin_setjmp
     returned a second time.  The registers this function's caller expects it
     to keep are restored from the frame the copy has read, so the function
     has to save them all in its prologue, as GCC makes a function that calls
     __builtin_setjmp do.  fork-probe loads a known value into each of them,
     calls fork and compares them afterwards. */
  if (__builtin_setjmp (fork_state.resume))
    {
      after_fork_child ();
      return 0;
    }
  pid = fork_parent ();

  /* The call above is not the last thing this function does, so it stays a
     call and this frame stays below the one that called fork. */
  __asm__ volatile ("" : "+r" (pid));
  return pid;
}

pid_t
fork (void)
{
  return w32_fork_expecting (GetModuleHandleW (0));
}
