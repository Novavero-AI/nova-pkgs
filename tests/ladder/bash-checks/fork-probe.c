/* fork-probe: win32/fork.c tried from C, as the checks' builder runs it.
   The probe is the shell the port's main starts: it provides w32_bash_main
   where bash's main will be, and a malloc over sbrk, as bash's is, so that
   the arguments the C runtime copies before main are in the shell region.

   `fork-probe' runs the cases, writing one line for each, which says what
   was tried and whether it held, and the count of those that did not.  A
   line that fails has its detail on standard error.  The count is 0 for a
   probe whose lines all say yes, and checks.sh compares them with the
   answer file.

   `fork-probe fallback' runs the first two cases with the region's
   preferred address taken, so that the region is elsewhere and a copy has
   to move its own to the parent's.

   `fork-probe fault' makes the access violation a program of the shell's
   own could suffer, with a SIGSEGV handler that jumps out, and checks that
   the handler ran: the one case that has the exception dispatcher walk the
   shell stack.  It is a run of its own so that a process that dies of the
   fault, which is what a failure looks like, costs only its own line.

   `fork-probe measure' prints what the address space looks like, and
   whether processes of this program share an image base, for the build log:
   the output differs between machines and is not checked.

   `fork-probe base' prints the image's base and nothing else. */

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <errno.h>
#include <locale.h>
#include <setjmp.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <fcntl.h>
#include <io.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include "port.h"

#define FALLBACK_MODE "fallback"

/* ---------------------------------------------------------------------- */
/* malloc over sbrk                                                       */
/* ---------------------------------------------------------------------- */

/* Memory is never reused, so that nothing here depends on a free list. */
#define ALLOC_ALIGN 16

union block
{
  size_t size;
  char align[ALLOC_ALIGN];
};

/* In `fallback' mode the region's preferred address is taken before the
   region is reserved, which is at the first call of malloc, so that the
   region goes elsewhere.  The reservation is never released, and a failed
   one means the address was taken already, which is as good. */
static void
take_preferred_base (void)
{
  if (strstr (GetCommandLineA (), " " FALLBACK_MODE) != 0)
    VirtualAlloc (SHELL_PREFERRED_BASE, SHELL_REGION_BYTES, MEM_RESERVE, PAGE_NOACCESS);
}

void *
malloc (size_t bytes)
{
  static int started;
  union block *block;
  void *memory;

  if (!started)
    {
      started = 1;
      take_preferred_base ();
    }
  memory = sbrk ((ptrdiff_t) (sizeof (*block) + ((bytes + ALLOC_ALIGN - 1) & ~(size_t) (ALLOC_ALIGN - 1))));
  if (memory == (void *) -1)
    return 0;
  block = memory;
  block->size = bytes;
  return block + 1;
}

void
free (void *memory)
{
  (void) memory;
}

void *
calloc (size_t count, size_t bytes)
{
  if (bytes != 0 && count > SIZE_MAX / bytes)
    return 0;
  return malloc (count * bytes);
}

void *
realloc (void *memory, size_t bytes)
{
  void *grown;
  size_t had;

  if (memory == 0)
    return malloc (bytes);
  grown = malloc (bytes);
  if (grown == 0)
    return 0;
  had = ((union block *) memory)[-1].size;
  memcpy (grown, memory, had < bytes ? had : bytes);
  return grown;
}

/* ---------------------------------------------------------------------- */
/* Saying what held                                                       */
/* ---------------------------------------------------------------------- */

static int failures;

/* The process's own id, which a copy must not have. */
static pid_t parent_pid;

/* One line of the answer: CLAIM and whether it holds. */
static void
check (int holds, const char *claim)
{
  printf ("%s: %s\n", claim, holds ? "yes" : "NO");
  fflush (stdout);
  if (!holds)
    failures++;
}

/* What the log needs to see why a line says NO. */
static void
detail (const char *format, ...)
{
  va_list ap;

  va_start (ap, format);
  vfprintf (stderr, format, ap);
  va_end (ap);
  fputc ('\n', stderr);
}

/* Fork a copy that runs BODY and exits with what it returns.  Returns the
   copy's wait status, or -1 where fork or waitpid fails. */
static int
copy_status (int (*body) (void))
{
  pid_t pid;
  int status;

  pid = fork ();
  if (pid < 0)
    {
      detail ("fork failed: errno %d, copy's exit %lx", errno, (unsigned long) w32_fork_failure);
      return -1;
    }
  if (pid == 0)
    exit (body ());
  if (waitpid (pid, &status, 0) != pid)
    return -1;
  return status;
}

static int
exited_with (int status, int code)
{
  return status != -1 && WIFEXITED (status) && WEXITSTATUS (status) == code;
}

static void
make_pipe (int fds[2])
{
  if (pipe (fds) != 0)
    {
      detail ("pipe failed: errno %d", errno);
      exit (2);
    }
}

/* ---------------------------------------------------------------------- */
/* Cases                                                                  */
/* ---------------------------------------------------------------------- */

static int
copy_has_own_pid (void)
{
  return (pid_t) getpid () != parent_pid ? 0 : 1;
}

static void
test_returns (void)
{
  pid_t pid;
  int status;

  pid = fork ();
  if (pid == 0)
    exit (copy_has_own_pid ());
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  check (pid > 0 && pid != parent_pid && exited_with (status, 0),
	 "fork gives the parent the copy's pid and the copy 0, in a process of its own");
}

/* The memory of the four kinds that a copy has to find: initialised data,
   zero-initialised data, the heap and the stack.  Each is reached through a
   volatile access, so that the compiler, which sees no way for fork to
   change a variable whose address it keeps to itself, does not decide what
   a later read finds without making it. */
#define MEMORY_BYTES 1024
#define DATA_ORIGINAL 7
#define BSS_ORIGINAL 11
static volatile int data_value = DATA_ORIGINAL;
static volatile int bss_value;

static unsigned char
pattern (size_t i)
{
  return (unsigned char) (i * 7 + 3);
}

static int
original_memory (const volatile unsigned char *stack_array, const volatile unsigned char *heap_array)
{
  size_t i;

  if (data_value != DATA_ORIGINAL || bss_value != BSS_ORIGINAL)
    return 0;
  for (i = 0; i < MEMORY_BYTES; i++)
    if (stack_array[i] != pattern (i) || heap_array[i] != pattern (i))
      return 0;
  return 1;
}

/* What the copy exits with when it finds its memory is not the parent's. */
#define COPY_LACKS_MEMORY 1
#define COPY_SEES_LATER_WRITE 2
#define COPY_CANNOT_WAIT 3

#define PARENT_WROTE 0xAA
#define COPY_WROTE 0xEE
#define DATA_PARENT 8
#define DATA_COPY 9

static void
test_memory (void)
{
  unsigned char stack_storage[MEMORY_BYTES];
  volatile unsigned char *stack_array = stack_storage;
  volatile unsigned char *heap_array;
  int go[2], status, code, parent_kept;
  size_t i;
  pid_t pid;
  char byte;

  heap_array = malloc (MEMORY_BYTES);
  for (i = 0; i < MEMORY_BYTES; i++)
    stack_array[i] = heap_array[i] = pattern (i);
  data_value = DATA_ORIGINAL;
  bss_value = BSS_ORIGINAL;

  make_pipe (go);
  pid = fork ();
  if (pid == 0)
    {
      close (go[1]);
      if (!original_memory (stack_array, heap_array))
	exit (COPY_LACKS_MEMORY);
      if (read (go[0], &byte, 1) != 1)
	exit (COPY_CANNOT_WAIT);
      if (!original_memory (stack_array, heap_array))
	exit (COPY_SEES_LATER_WRITE);
      data_value = DATA_COPY;
      bss_value = DATA_COPY;
      stack_array[1] = heap_array[1] = COPY_WROTE;
      exit (0);
    }
  close (go[0]);
  data_value = DATA_PARENT;
  bss_value = DATA_PARENT;
  stack_array[0] = heap_array[0] = PARENT_WROTE;
  if (write (go[1], "x", 1) != 1)
    detail ("write failed: errno %d", errno);
  close (go[1]);
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  code = (status != -1 && WIFEXITED (status)) ? WEXITSTATUS (status) : -1;

  parent_kept = data_value == DATA_PARENT && bss_value == DATA_PARENT
    && stack_array[0] == PARENT_WROTE && heap_array[0] == PARENT_WROTE
    && stack_array[1] == pattern (1) && heap_array[1] == pattern (1);
  if (code != 0 || !parent_kept)
    detail ("copy's exit %d, parent kept its writes %d", code, parent_kept);
  check (code == 0 || code == COPY_SEES_LATER_WRITE, "the copy sees the parent's globals, heap and stack");
  check (code == 0 && parent_kept, "a write after the fork stays in the process that made it");
}

#define PIPE_TEXT "from the copy"

static void
test_pipe (void)
{
  int fds[2], n, total, status;
  char text[sizeof (PIPE_TEXT) + 8];
  pid_t pid;

  make_pipe (fds);
  pid = fork ();
  if (pid == 0)
    {
      close (fds[0]);
      exit (write (fds[1], PIPE_TEXT, strlen (PIPE_TEXT)) == (int) strlen (PIPE_TEXT) ? 0 : 1);
    }
  close (fds[1]);
  total = 0;
  while ((n = read (fds[0], text + total, (unsigned) (sizeof (text) - 1 - total))) > 0)
    total += n;
  text[total] = '\0';
  close (fds[0]);
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  if (strcmp (text, PIPE_TEXT) != 0)
    detail ("read \"%s\"", text);
  check (exited_with (status, 0) && strcmp (text, PIPE_TEXT) == 0, "a pipe carries the copy's bytes to the parent");
}

static void
test_cloexec (void)
{
  int fds[2], status;
  char byte;
  pid_t pid;

  make_pipe (fds);
  fcntl (fds[1], F_SETFD, FD_CLOEXEC);
  pid = fork ();
  if (pid == 0)
    exit (fcntl (fds[1], F_GETFD) == FD_CLOEXEC && write (fds[1], "x", 1) == 1 ? 0 : 1);
  status = -1;
  byte = 0;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  if (read (fds[0], &byte, 1) != 1)
    byte = 0;
  close (fds[0]);
  close (fds[1]);
  check (exited_with (status, 0) && byte == 'x', "a close-on-exec descriptor is open in the copy and still close-on-exec");
}

#define APPEND_FILE "fork-append.txt"
#define APPEND_CONTENT "one\ntwo\n"

static void
test_append (void)
{
  char text[sizeof (APPEND_CONTENT) + 8];
  int fd, status, n;
  pid_t pid;

  fd = open (APPEND_FILE, O_WRONLY | O_CREAT | O_TRUNC | O_APPEND, 0600);
  if (fd < 0 || write (fd, "one\n", 4) != 4)
    {
      detail ("cannot write %s: errno %d", APPEND_FILE, errno);
      check (0, "a descriptor that appends still appends in the copy");
      return;
    }
  pid = fork ();
  if (pid == 0)
    exit ((fcntl (fd, F_GETFL) & O_APPEND) && lseek (fd, 0, SEEK_SET) == 0 && write (fd, "two\n", 4) == 4 ? 0 : 1);
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  close (fd);

  n = 0;
  fd = open (APPEND_FILE, O_RDONLY);
  if (fd >= 0)
    {
      n = read (fd, text, sizeof (text) - 1);
      close (fd);
    }
  text[n > 0 ? n : 0] = '\0';
  unlink (APPEND_FILE);
  if (strcmp (text, APPEND_CONTENT) != 0)
    detail ("the file holds \"%s\"", text);
  check (exited_with (status, 0) && strcmp (text, APPEND_CONTENT) == 0, "a descriptor that appends still appends in the copy");
}

#define GRANDCHILD_CODE 5

static int
copy_forks_a_copy (void)
{
  pid_t pid;
  int status;

  pid = fork ();
  if (pid == 0)
    exit (GRANDCHILD_CODE);
  if (pid < 0 || waitpid (pid, &status, 0) != pid)
    return 1;
  return exited_with (status, GRANDCHILD_CODE) ? 0 : 2;
}

static void
test_grandchild (void)
{
  check (exited_with (copy_status (copy_forks_a_copy), 0), "a copy can fork a copy of its own");
}

/* longjmp from the copy to a setjmp the parent made before it forked: the
   unwind runs over the frames of the adopted stack. */
static jmp_buf before_fork;
#define LONGJMP_VALUE 7
#define LONGJMP_DEPTH 3
#define LONGJMP_EXIT 21

static int __attribute__ ((noinline))
jump_back (int depth)
{
  volatile int pad;

  pad = depth;
  if (depth == 0)
    longjmp (before_fork, LONGJMP_VALUE);
  return jump_back (depth - 1) + pad;
}

static void
test_longjmp (void)
{
  volatile pid_t pid;
  int status, value;

  value = setjmp (before_fork);
  if (value != 0)
    exit (value == LONGJMP_VALUE ? LONGJMP_EXIT : 1);
  pid = fork ();
  if (pid == 0)
    jump_back (LONGJMP_DEPTH);
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  check (exited_with (status, LONGJMP_EXIT), "longjmp in the copy returns to a setjmp from before the fork");
}

/* fork at the bottom of 1 MiB of recursion, and the copy returns through
   every frame, each of which checks what it wrote before the fork. */
#define RECURSE_PAD_BYTES 256
#define RECURSE_BYTES ((size_t) 1 << 20)
#define RECURSE_DEPTH (RECURSE_BYTES / RECURSE_PAD_BYTES)

static int copy_at_bottom;
static pid_t copy_pid;
static size_t depth_bytes;

static int __attribute__ ((noinline))
recurse (size_t depth, const char *top)
{
  volatile unsigned char pad[RECURSE_PAD_BYTES];
  size_t i;
  int bad;
  pid_t pid;

  for (i = 0; i < RECURSE_PAD_BYTES; i++)
    pad[i] = (unsigned char) (depth + i);
  if (depth == RECURSE_DEPTH)
    {
      depth_bytes = (size_t) (top - (const char *) pad);
      pid = fork ();
      if (pid == 0)
	copy_at_bottom = 1;
      else
	copy_pid = pid;
      bad = pid < 0;
    }
  else
    bad = recurse (depth + 1, top);
  for (i = 0; i < RECURSE_PAD_BYTES; i++)
    if (pad[i] != (unsigned char) (depth + i))
      bad = 1;
  return bad;
}

static void
test_recursion (void)
{
  char top = 0;
  int bad, status;

  bad = recurse (0, &top);
  if (copy_at_bottom)
    exit (bad);
  status = -1;
  if (copy_pid > 0 && waitpid (copy_pid, &status, 0) != copy_pid)
    status = -1;
  if (depth_bytes < RECURSE_BYTES)
    detail ("the recursion used %lu bytes", (unsigned long) depth_bytes);
  check (!bad && exited_with (status, 0) && depth_bytes >= RECURSE_BYTES, "fork 1 MiB down the stack gives a copy that returns through every frame");
}

#define EXIT_CODE 42

static int
copy_exits (void)
{
  return EXIT_CODE;
}

static int
copy_is_terminated (void)
{
  kill (getpid (), SIGTERM);
  return 0;
}

static void
test_wait_status (void)
{
  int exit_status, signal_status;

  exit_status = copy_status (copy_exits);
  signal_status = copy_status (copy_is_terminated);
  check (exited_with (exit_status, EXIT_CODE) && signal_status != -1 && WIFSIGNALED (signal_status)
	 && WTERMSIG (signal_status) == SIGTERM,
	 "waitpid reports a copy's exit code, and a signal that ended it as that signal");
}

static volatile sig_atomic_t caught;

static void
on_term (int sig)
{
  (void) sig;
  caught = 1;
}

static int
copy_raises_ignored (void)
{
  raise (SIGTERM);
  return 0;
}

static int
copy_catches (void)
{
  raise (SIGTERM);
  return caught ? 0 : 1;
}

static void
test_signal_handlers (void)
{
  struct sigaction action;
  int ignored, handled;

  memset (&action, 0, sizeof (action));
  action.sa_handler = SIG_IGN;
  sigaction (SIGTERM, &action, 0);
  ignored = copy_status (copy_raises_ignored);
  action.sa_handler = on_term;
  sigaction (SIGTERM, &action, 0);
  handled = copy_status (copy_catches);
  action.sa_handler = SIG_DFL;
  sigaction (SIGTERM, &action, 0);
  check (exited_with (ignored, 0) && exited_with (handled, 0),
	 "a signal the parent ignores is ignored in the copy, and one it catches is caught");
}

static int
copy_has_no_pending (void)
{
  sigset_t pending, blocked;

  sigpending (&pending);
  sigprocmask (SIG_BLOCK, 0, &blocked);
  return !sigismember (&pending, SIGUSR1) && sigismember (&blocked, SIGUSR1) ? 0 : 1;
}

static void
test_pending_signals (void)
{
  struct sigaction action;
  sigset_t set, pending;
  int status, still_pending;

  sigemptyset (&set);
  sigaddset (&set, SIGUSR1);
  sigprocmask (SIG_BLOCK, &set, 0);
  kill (getpid (), SIGUSR1);
  status = copy_status (copy_has_no_pending);
  sigpending (&pending);
  still_pending = sigismember (&pending, SIGUSR1);

  memset (&action, 0, sizeof (action));
  action.sa_handler = SIG_IGN;
  sigaction (SIGUSR1, &action, 0);
  sigprocmask (SIG_UNBLOCK, &set, 0);
  check (exited_with (status, 0) && still_pending,
	 "a signal pending in the parent is not pending in the copy, and the blocked mask is the same");
}

#define UMASK_VALUE _S_IWRITE
#define LOCALE_NAME "English_United States.1252"
static char locale_in_parent[256];

static int
copy_has_umask_and_locale (void)
{
  const char *locale;
  int mask;

  locale = setlocale (LC_ALL, 0);
  mask = umask (0);
  if (mask == UMASK_VALUE && locale != 0 && strcmp (locale, locale_in_parent) == 0)
    return 0;
  detail ("the copy has umask %o and locale [%s], and its parent %o and [%s]", mask,
	  locale ? locale : "nothing", UMASK_VALUE, locale_in_parent);
  return 1;
}

static void
test_umask_and_locale (void)
{
  const char *locale;
  int status;

  umask (UMASK_VALUE);
  locale = setlocale (LC_ALL, LOCALE_NAME);
  if (locale == 0 || strlen (locale) >= sizeof (locale_in_parent) || strcmp (locale, "C") == 0)
    {
      detail ("setlocale (%s) gave %s", LOCALE_NAME, locale ? locale : "nothing");
      check (0, "the copy has the parent's umask and locale");
      return;
    }
  strcpy (locale_in_parent, locale);
  status = copy_status (copy_has_umask_and_locale);
  setlocale (LC_ALL, "C");
  umask (0);
  check (exited_with (status, 0), "the copy has the parent's umask and locale");
}

/* A C library can keep the name that setlocale gives in a block of the
   process's heap, after a count of its users, as the UCRT does.  A block of that
   size takes any free place once the heap has had many, so each round fills as
   many as this, which overwrites the name if its block is free, and leaves them
   free for the round after it. */
#define NAME_BLOCK_BYTES (sizeof (long) + sizeof (LOCALE_NAME))
#define NAME_BLOCKS 256
#define NAME_ROUNDS 16

/* Whether the name that setlocale gives stays as it is while the process's heap
   is used. */
static int
name_stays (void)
{
  static void *blocks[NAME_BLOCKS];
  const char *name;
  int i, same;

  name = setlocale (LC_ALL, LOCALE_NAME);
  for (i = 0; i < NAME_BLOCKS; i++)
    {
      blocks[i] = HeapAlloc (GetProcessHeap (), 0, NAME_BLOCK_BYTES);
      if (blocks[i] != 0)
	memset (blocks[i], 'x', NAME_BLOCK_BYTES);
    }
  same = name != 0 && strncmp (name, LOCALE_NAME, sizeof (LOCALE_NAME)) == 0;
  for (i = 0; i < NAME_BLOCKS; i++)
    if (blocks[i] != 0)
      HeapFree (GetProcessHeap (), 0, blocks[i]);
  return same;
}

static void
test_locale_name (void)
{
  int round, stayed;

  stayed = 0;
  for (round = 0; round < NAME_ROUNDS; round++)
    stayed += name_stays ();
  setlocale (LC_ALL, "C");
  if (stayed != NAME_ROUNDS)
    detail ("the name setlocale gave stayed as it was in %d rounds of %d", stayed, NAME_ROUNDS);
  check (stayed == NAME_ROUNDS, "the name setlocale gives is not in memory that is freed");
}

static int
copy_has_no_children (void)
{
  errno = 0;
  return waitpid (-1, 0, WNOHANG) == -1 && errno == ECHILD ? 0 : 1;
}

static void
test_no_children (void)
{
  int hold[2], status, held_status, parent_reaped;
  pid_t holder, tester, reaped;
  char byte;

  /* The parent has a child while the copy asks for one, so that the answer
     is ECHILD for want of children of the copy's, not for want of any. */
  make_pipe (hold);
  holder = fork ();
  if (holder == 0)
    {
      close (hold[1]);
      exit (read (hold[0], &byte, 1) == 0 ? 0 : 1);
    }
  close (hold[0]);
  tester = fork ();
  if (tester == 0)
    exit (copy_has_no_children ());
  status = -1;
  if (tester > 0 && waitpid (tester, &status, 0) != tester)
    status = -1;
  close (hold[1]);
  held_status = -1;
  reaped = holder > 0 ? waitpid (holder, &held_status, 0) : -1;
  parent_reaped = reaped == holder && exited_with (held_status, 0);
  check (exited_with (status, 0) && parent_reaped, "a copy has no children, and waitpid says so while its parent has one");
}

static volatile long seed = 5;

static long __attribute__ ((noinline))
combine (long a, long b, long c, long d, long e, long f, long g, long h, double x, double y, double z)
{
  return a + 2 * b + 3 * c + 5 * d + 7 * e + 11 * f + 13 * g + 17 * h + (long) (x + 2 * y + 3 * z);
}

/* Many values live across the call to fork, so that some are in the
   registers a function must keep for its caller and so are saved in the
   frame fork's function holds. */
static int __attribute__ ((noinline))
registers_across_fork (void)
{
  long a, b, c, d, e, f, g, h, expected;
  double x, y, z;
  pid_t pid;
  int status;

  a = seed + 1;
  b = a * 3;
  c = b ^ 0x55;
  d = c + a;
  e = d * 5;
  f = e - b;
  g = f ^ a;
  h = g + 11;
  x = (double) a * 2;
  y = (double) b * 3;
  z = (double) c * 5;
  expected = combine (a, b, c, d, e, f, g, h, x, y, z);
  pid = fork ();
  if (pid == 0)
    exit (combine (a, b, c, d, e, f, g, h, x, y, z) == expected ? 0 : 1);
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  return exited_with (status, 0) && combine (a, b, c, d, e, f, g, h, x, y, z) == expected;
}

static void
test_registers (void)
{
  check (registers_across_fork (), "a function's locals are the same in the copy after fork returns");
}

/* The registers a function keeps for its caller under the Windows x64
   convention, but rbp, which is the frame pointer, and the values each is
   given: the ten vector registers xmm6 to xmm15 as 16 bytes each, then the
   seven general registers rbx, rsi, rdi and r12 to r15. */
#define KNOWN_VECTORS 10
#define KNOWN_GENERAL 7

struct known_registers
{
  unsigned long long vector[KNOWN_VECTORS][2];
  unsigned long long general[KNOWN_GENERAL];
};

static const struct known_registers known __attribute__ ((aligned (16))) = {
  {
    { 0x0606060606060606ULL, 0xa6a6a6a6a6a6a6a6ULL },
    { 0x0707070707070707ULL, 0xa7a7a7a7a7a7a7a7ULL },
    { 0x0808080808080808ULL, 0xa8a8a8a8a8a8a8a8ULL },
    { 0x0909090909090909ULL, 0xa9a9a9a9a9a9a9a9ULL },
    { 0x0a0a0a0a0a0a0a0aULL, 0xaaaaaaaaaaaaaaaaULL },
    { 0x0b0b0b0b0b0b0b0bULL, 0xababababababababULL },
    { 0x0c0c0c0c0c0c0c0cULL, 0xacacacacacacacacULL },
    { 0x0d0d0d0d0d0d0d0dULL, 0xadadadadadadadadULL },
    { 0x0e0e0e0e0e0e0e0eULL, 0xaeaeaeaeaeaeaeaeULL },
    { 0x0f0f0f0f0f0f0f0fULL, 0xafafafafafafafafULL }
  },
  {
    0x1b1b1b1b1b1b1b1bULL, 0x1c1c1c1c1c1c1c1cULL, 0x1d1d1d1d1d1d1d1dULL,
    0x1e1e1e1e1e1e1e1eULL, 0x1f1f1f1f1f1f1f1fULL, 0x2020202020202020ULL,
    0x2121212121212121ULL
  }
};

/* Call fork with each register a function keeps for its caller holding its
   known value, and compare them when fork has returned, in the parent and
   in the copy.  *DIFFERENT is 0 where every one was as it was, and the
   bits that differ otherwise.  The block is written in assembly because the
   compiler decides which registers its own values occupy and so cannot be
   made to fill all of them.

   The stack is aligned and given its 32 bytes of shadow space here, as the
   block may be reached with the stack at any alignment, and rbp keeps the
   old stack pointer across the call because fork keeps rbp for its caller.
   The registers fork and the comparison use, rax, rcx, rdx, r8 to r11 and
   xmm0 to xmm5, are named as changed, as are the ones the block fills, so
   the compiler saves and restores those for this function's caller. */
static pid_t __attribute__ ((noinline))
fork_with_known_registers (unsigned long long *different)
{
  pid_t pid;
  unsigned long long mask;

  __asm__ volatile (
    "leaq %[known], %%rax\n\t"
    "movups   0(%%rax), %%xmm6\n\t"
    "movups  16(%%rax), %%xmm7\n\t"
    "movups  32(%%rax), %%xmm8\n\t"
    "movups  48(%%rax), %%xmm9\n\t"
    "movups  64(%%rax), %%xmm10\n\t"
    "movups  80(%%rax), %%xmm11\n\t"
    "movups  96(%%rax), %%xmm12\n\t"
    "movups 112(%%rax), %%xmm13\n\t"
    "movups 128(%%rax), %%xmm14\n\t"
    "movups 144(%%rax), %%xmm15\n\t"
    "movq 160(%%rax), %%rbx\n\t"
    "movq 168(%%rax), %%rsi\n\t"
    "movq 176(%%rax), %%rdi\n\t"
    "movq 184(%%rax), %%r12\n\t"
    "movq 192(%%rax), %%r13\n\t"
    "movq 200(%%rax), %%r14\n\t"
    "movq 208(%%rax), %%r15\n\t"
    "pushq %%rbp\n\t"
    "movq %%rsp, %%rbp\n\t"
    "andq $-16, %%rsp\n\t"
    "subq $32, %%rsp\n\t"
    "call fork\n\t"
    "movq %%rbp, %%rsp\n\t"
    "popq %%rbp\n\t"
    "movq %%rax, %%r8\n\t"
    "leaq %[known], %%rax\n\t"
    "xorl %%edx, %%edx\n\t"
    "movq %%rbx, %%rcx\n\t"
    "xorq 160(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%rsi, %%rcx\n\t"
    "xorq 168(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%rdi, %%rcx\n\t"
    "xorq 176(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%r12, %%rcx\n\t"
    "xorq 184(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%r13, %%rcx\n\t"
    "xorq 192(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%r14, %%rcx\n\t"
    "xorq 200(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%r15, %%rcx\n\t"
    "xorq 208(%%rax), %%rcx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups   0(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm6, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups  16(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm7, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups  32(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm8, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups  48(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm9, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups  64(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm10, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups  80(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm11, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups  96(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm12, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups 112(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm13, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups 128(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm14, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movups 144(%%rax), %%xmm0\n\t"
    "pcmpeqb %%xmm15, %%xmm0\n\t"
    "pmovmskb %%xmm0, %%ecx\n\t"
    "xorl $0xffff, %%ecx\n\t"
    "orq %%rcx, %%rdx\n\t"
    "movq %%r8, %%rax"
    : "=&a" (pid), "=&d" (mask)
    : [known] "m" (known)
    : "rbx", "rsi", "rdi", "r12", "r13", "r14", "r15",
      "rcx", "r8", "r9", "r10", "r11",
      "xmm0", "xmm1", "xmm2", "xmm3", "xmm4", "xmm5", "xmm6", "xmm7",
      "xmm8", "xmm9", "xmm10", "xmm11", "xmm12", "xmm13", "xmm14", "xmm15",
      "cc", "memory");
  *different = mask;
  return pid;
}

static void
test_saved_registers (void)
{
  unsigned long long different;
  int status;
  pid_t pid;

  different = 1;
  pid = fork_with_known_registers (&different);
  if (pid == 0)
    {
      if (different != 0)
	detail ("in the copy, registers differ: %08lx%08lx", (unsigned long) (different >> 32),
		(unsigned long) (different & 0xffffffffUL));
      exit (different == 0 ? 0 : 1);
    }
  status = -1;
  if (pid > 0 && waitpid (pid, &status, 0) != pid)
    status = -1;
  if (different != 0)
    detail ("in the parent, registers differ: %08lx%08lx", (unsigned long) (different >> 32),
	    (unsigned long) (different & 0xffffffffUL));
  check (pid > 0 && different == 0 && exited_with (status, 0),
	 "fork returns in the parent and in the copy with every register a function keeps as it was");
}

#define ENVIRONMENT_NAME "FORK_PROBE_VARIABLE"
#define ENVIRONMENT_VALUE "set in the heap"

static int
copy_reads_environment (void)
{
  const char *value;

  value = getenv (ENVIRONMENT_NAME);
  return value != 0 && strcmp (value, ENVIRONMENT_VALUE) == 0 ? 0 : 1;
}

/* An environment array in the heap, as bash's export_env is, is the one the C
   runtime reads in the copy, which has only the environment Windows gave it
   to start from. */
static void
test_environment (void)
{
  char **saved, **heap_environment, *entry;
  int status, parent_reads;

  heap_environment = malloc (2 * sizeof (*heap_environment));
  entry = malloc (sizeof (ENVIRONMENT_NAME "=" ENVIRONMENT_VALUE));
  strcpy (entry, ENVIRONMENT_NAME "=" ENVIRONMENT_VALUE);
  heap_environment[0] = entry;
  heap_environment[1] = 0;
  saved = _environ;
  _environ = heap_environment;
  parent_reads = getenv (ENVIRONMENT_NAME) != 0 && strcmp (getenv (ENVIRONMENT_NAME), ENVIRONMENT_VALUE) == 0;
  status = copy_status (copy_reads_environment);
  _environ = saved;
  if (!parent_reads)
    detail ("getenv does not read the array in the parent");
  check (parent_reads && exited_with (status, 0),
	 "an environment array in the heap, as bash's is, is the copy's environment too");
}

static char *
allocation_base (const void *address)
{
  MEMORY_BASIC_INFORMATION info;

  if (VirtualQuery (address, &info, sizeof (info)) != sizeof (info))
    return 0;
  return info.AllocationBase;
}

static int
region_matches (const MEMORY_BASIC_INFORMATION *info, DWORD state, SIZE_T bytes)
{
  return info->State == state && info->RegionSize >= bytes;
}

static void
test_region (char *argv0)
{
  MEMORY_BASIC_INFORMATION guard, stack;
  PNT_TIB tib;
  char *base, *block, here = 0;
  int in_order;

  block = malloc (1);
  base = allocation_base (&here);
  check (base != 0 && allocation_base (argv0) == base && allocation_base (block) == base,
	 "argv[0], a heap block and a stack variable lie in one region");

  in_order = base != 0
    && VirtualQuery (base, &guard, sizeof (guard)) == sizeof (guard)
    && VirtualQuery (base + SHELL_GUARD_BYTES, &stack, sizeof (stack)) == sizeof (stack)
    && region_matches (&guard, MEM_RESERVE, SHELL_GUARD_BYTES) && guard.RegionSize == SHELL_GUARD_BYTES
    && region_matches (&stack, MEM_COMMIT, SHELL_STACK_BYTES) && stack.Protect == PAGE_READWRITE
    && &here >= base + SHELL_GUARD_BYTES && &here < base + SHELL_GUARD_BYTES + SHELL_STACK_BYTES
    && block >= base + SHELL_GUARD_BYTES + SHELL_STACK_BYTES;
  /* The TIB's bounds, which w32_adopt_stack sets and the exception
     dispatcher and RtlUnwindEx read, are read directly. */
  tib = (PNT_TIB) NtCurrentTeb ();
  check (in_order && base != 0 && (char *) tib->StackLimit == base + SHELL_GUARD_BYTES
	 && (char *) tib->StackBase == base + SHELL_GUARD_BYTES + SHELL_STACK_BYTES,
	 "the region holds an unmapped guard, the stack and the heap in that order, and the thread's stack is the region's");
}

static void
test_wrong_image_base (void)
{
  pid_t pid;
  int error;

  errno = 0;
  pid = w32_fork_expecting ((const char *) GetModuleHandleW (0) + SHELL_GUARD_BYTES);
  error = errno;
  if (pid != -1 || error != ENOMEM)
    detail ("fork gave %ld with errno %d", (long) pid, error);
  errno = 0;
  check (pid == -1 && error == ENOMEM && waitpid (-1, 0, WNOHANG) == -1 && errno == ECHILD,
	 "a copy that finds the image at another address is refused with ENOMEM, which bash does not retry, and no copy is left");
}

#define MANY_FORKS 200

static void
test_many_forks (void)
{
  DWORD before, after;
  pid_t pid;
  int i, bad;

  /* One copy first, so that what a first fork opens for good is open. */
  pid = fork ();
  if (pid == 0)
    _exit (0);
  if (pid < 0 || waitpid (pid, 0, 0) != pid)
    {
      check (0, "200 forks leave the process's handle count as it was");
      return;
    }
  bad = !GetProcessHandleCount (GetCurrentProcess (), &before);
  for (i = 0; i < MANY_FORKS && !bad; i++)
    {
      pid = fork ();
      if (pid == 0)
	_exit (0);
      bad = pid < 0 || waitpid (pid, 0, 0) != pid;
    }
  bad = bad || !GetProcessHandleCount (GetCurrentProcess (), &after);
  if (!bad && before != after)
    detail ("handles %lu before, %lu after", (unsigned long) before, (unsigned long) after);
  check (!bad && before == after, "200 forks leave the process's handle count as it was");
}

/* ---------------------------------------------------------------------- */
/* Measuring                                                              */
/* ---------------------------------------------------------------------- */

#define BASE_SAMPLES 4

static const char *
type_name (DWORD type)
{
  switch (type)
    {
    case MEM_IMAGE:
      return "image";
    case MEM_MAPPED:
      return "mapped";
    default:
      return "private";
    }
}

static void
print_group (const char *base, SIZE_T bytes, DWORD type)
{
  if (base != 0)
    printf ("  %p %8lu KiB %s\n", (const void *) base, (unsigned long) (bytes >> 10), type_name (type));
}

/* Each allocation of the process, in address order. */
static void
print_map (void)
{
  MEMORY_BASIC_INFORMATION info;
  SYSTEM_INFO system;
  const char *at, *group;
  SIZE_T bytes;
  DWORD type;

  GetSystemInfo (&system);
  group = 0;
  bytes = 0;
  type = 0;
  for (at = 0; (const void *) at < system.lpMaximumApplicationAddress; at = (const char *) info.BaseAddress + info.RegionSize)
    {
      if (VirtualQuery (at, &info, sizeof (info)) != sizeof (info))
	break;
      if (info.State == MEM_FREE)
	continue;
      if (info.AllocationBase != group)
	{
	  print_group (group, bytes, type);
	  group = info.AllocationBase;
	  bytes = 0;
	  type = info.Type;
	}
      bytes += info.RegionSize;
    }
  print_group (group, bytes, type);
}

/* The image base of a new process of this program, started while this one
   runs; 0 and the text of it in TEXT, or -1. */
static int
spawned_base (char *text, size_t size)
{
  char *const args[] = { (char *) "fork-probe", (char *) "base", 0 };
  int fds[2], saved, n;
  pid_t pid;

  if (pipe (fds) != 0)
    return -1;
  fflush (stdout);
  saved = dup (1);
  dup2 (fds[1], 1);
  pid = w32_spawnve (w32_executable_path (), args, environ, 0, 0);
  dup2 (saved, 1);
  close (saved);
  close (fds[1]);
  n = pid > 0 ? read (fds[0], text, (unsigned) (size - 1)) : -1;
  close (fds[0]);
  if (pid > 0)
    waitpid (pid, 0, 0);
  if (n <= 0)
    return -1;
  while (n > 0 && (text[n - 1] == '\n' || text[n - 1] == '\r'))
    n--;
  text[n] = '\0';
  return 0;
}

static int
measure (void)
{
  const char *preferred_holder;
  MEMORY_BASIC_INFORMATION info;
  char text[64], *base, here = 0;
  int i;
  pid_t pid;

  base = allocation_base (&here);
  printf ("measured: image base %p\n", (const void *) GetModuleHandleW (0));
  printf ("measured: region at %p, %s the preferred base %p\n", (const void *) base,
	  base == SHELL_PREFERRED_BASE ? "which is" : "which is not", (const void *) SHELL_PREFERRED_BASE);
  if (base != SHELL_PREFERRED_BASE && VirtualQuery (SHELL_PREFERRED_BASE, &info, sizeof (info)) == sizeof (info))
    {
      preferred_holder = info.State == MEM_FREE ? "free" : type_name (info.Type);
      printf ("measured: at the preferred base: %s, allocation %p, %lu bytes\n", preferred_holder,
	      (const void *) info.AllocationBase, (unsigned long) info.RegionSize);
    }
  printf ("measured: address map:\n");
  print_map ();

  printf ("measured: image base of a process of this program started beside this one:");
  for (i = 0; i < BASE_SAMPLES; i++)
    printf (" %s", spawned_base (text, sizeof (text)) == 0 ? text : "(failed)");
  printf ("\n");

  fflush (stdout);
  pid = fork ();
  if (pid == 0)
    _exit (0);
  if (pid > 0 && waitpid (pid, 0, 0) == pid)
    printf ("measured: fork made a copy\n");
  else
    printf ("measured: fork failed with errno %d, copy's exit %lx\n", errno, (unsigned long) w32_fork_failure);
  return 0;
}

/* ---------------------------------------------------------------------- */
/* A fault on the shell stack                                             */
/* ---------------------------------------------------------------------- */

#define FAULT_MODE "fault"

static jmp_buf after_fault;

static void
on_fault (int sig)
{
  (void) sig;
  longjmp (after_fault, 1);
}

/* An access violation in a function several frames down, with a SIGSEGV
   handler that jumps out of the handler to here.  The handler runs only if
   the dispatcher finds mingw's filter on the way up the shell stack. */
static void __attribute__ ((noinline))
fault_below (int depth)
{
  volatile int *nowhere;

  if (depth > 0)
    {
      fault_below (depth - 1);
      /* Code after the call keeps it a call, not a jump, so each level
         is a frame of its own. */
      __asm__ volatile ("" ::: "memory");
      return;
    }
  nowhere = 0;
  *nowhere = depth;
}

static int
fault_is_handled (void)
{
  struct sigaction action;

  /* A process that dies of the fault is reported by its exit status, so
     Windows is asked to report nothing and not to wait for anyone. */
  SetErrorMode (SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);
  memset (&action, 0, sizeof (action));
  action.sa_handler = on_fault;
  sigaction (SIGSEGV, &action, 0);
  if (setjmp (after_fault) == 0)
    {
      fault_below (3);
      return 0;
    }
  return 1;
}

/* ---------------------------------------------------------------------- */
/* Main                                                                   */
/* ---------------------------------------------------------------------- */

int
w32_bash_main (int argc, char **argv, char **envp)
{
  char *base, here = 0;

  (void) envp;
  /* Each line ends in a line feed alone, as the answer file's do, where
     the C library's text mode would end it in a carriage return too. */
  _setmode (_fileno (stdout), _O_BINARY);
  parent_pid = (pid_t) getpid ();
  if (argc >= 2 && strcmp (argv[1], "base") == 0)
    {
      printf ("%p\n", (const void *) GetModuleHandleW (0));
      return 0;
    }
  if (argc >= 2 && strcmp (argv[1], "measure") == 0)
    return measure ();
  if (argc >= 2 && strcmp (argv[1], FAULT_MODE) == 0)
    {
      check (fault_is_handled (), "a fault on the shell stack runs the program's SIGSEGV handler");
      printf ("%d failures\n", failures);
      return failures != 0;
    }

  if (argc >= 2 && strcmp (argv[1], FALLBACK_MODE) == 0)
    {
      base = allocation_base (&here);
      check (base != 0 && base != SHELL_PREFERRED_BASE, "the region is not at the preferred base");
      test_returns ();
      test_memory ();
      printf ("%d failures\n", failures);
      return failures != 0;
    }

  test_returns ();
  test_memory ();
  test_pipe ();
  test_cloexec ();
  test_append ();
  test_grandchild ();
  test_longjmp ();
  test_recursion ();
  test_wait_status ();
  test_signal_handlers ();
  test_pending_signals ();
  test_umask_and_locale ();
  test_locale_name ();
  test_environment ();
  test_no_children ();
  test_saved_registers ();
  test_registers ();
  test_region (argv[0]);
  test_wrong_image_base ();
  test_many_forks ();
  printf ("%d failures\n", failures);
  return failures != 0;
}
