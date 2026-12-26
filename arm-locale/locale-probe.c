/* locale-probe: what fork-probe's check of the umask and the locale finds, each
   part on a line of its own.  It is fork-probe with a main of its own, which
   runs the cases that come before that check, so that the process's heap is as
   it is there, and then says what the parent and its copy hold.

   A name that is not the one asked for is WRONG, and its bytes are on a line
   that begins with `bytes:', since they can differ in each run. */

#define w32_bash_main fork_probe_main
#include "fork-probe.c"
#undef w32_bash_main

#define NAME_BYTES sizeof (LOCALE_NAME)

/* BYTES are copied from where setlocale's answer was, which can be memory that
   has been freed. */
static void
say_name (const char *what, const char *bytes)
{
  size_t i;

  if (memcmp (bytes, LOCALE_NAME, NAME_BYTES) == 0)
    {
      printf ("%s: %s\n", what, LOCALE_NAME);
      return;
    }
  printf ("%s: WRONG\nbytes: %s:", what, what);
  for (i = 0; i < NAME_BYTES; i++)
    printf (" %02x", (unsigned char) bytes[i]);
  putchar ('\n');
}

/* A name that the C library holds. */
static const char *
or_nothing (const char *name)
{
  return name != 0 ? name : "nothing";
}

/* (setlocale) is the C library's own, and setlocale the port's. */
static int
copy_reports (void)
{
  const char *name;
  int error;

  printf ("copy, its locale: %s\n", or_nothing ((setlocale) (LC_ALL, 0)));
  printf ("copy, umask: %04o\n", umask (0));
  errno = 0;
  name = (setlocale) (LC_ALL, LOCALE_NAME);
  error = errno;
  printf ("copy, its own setlocale: %s, errno %d\n", or_nothing (name), error);
  return 0;
}

static void
report_fork (void)
{
  char answer[NAME_BYTES];
  const char *given;
  int status;

  umask (UMASK_VALUE);
  errno = 0;
  given = setlocale (LC_ALL, LOCALE_NAME);
  if (given == 0)
    {
      printf ("parent, the port's setlocale: nothing, errno %d\n", errno);
      return;
    }
  memcpy (answer, given, NAME_BYTES);
  status = copy_status (copy_reports);
  say_name ("parent, the port's setlocale", answer);
  printf ("parent, its locale: %s\n", or_nothing ((setlocale) (LC_ALL, 0)));
  printf ("parent, umask: %04o\n", umask (0));
  printf ("parent, the copy's wait status: %d\n", status);
}

/* The C library alone, with no fork and nothing of the port's: whether a name is
   still there once setlocale has been called again. */
static void
report_c_library (void)
{
  char bytes[NAME_BYTES];
  const char *first, *second;

  (setlocale) (LC_ALL, "C");
  first = (setlocale) (LC_ALL, LOCALE_NAME);
  second = (setlocale) (LC_ALL, 0);
  if (first == 0 || second == 0)
    {
      printf ("C library: setlocale gives nothing\n");
      return;
    }
  memcpy (bytes, first, NAME_BYTES);
  printf ("C library, the second name's place: %s\n", first == second ? "the first's" : "another");
  say_name ("C library, the first name after the second call", bytes);
}

int
w32_bash_main (int argc, char **argv, char **envp)
{
  char path[MAX_PATH];

  (void) argc;
  (void) argv;
  (void) envp;
  _setmode (_fileno (stdout), _O_BINARY);
  parent_pid = (pid_t) getpid ();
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
  report_fork ();
  report_c_library ();
  if (GetModuleFileNameA (GetModuleHandleA ("ucrtbase.dll"), path, sizeof (path)) != 0)
    printf ("C library, its file: %s\n", path);
  return failures != 0;
}
