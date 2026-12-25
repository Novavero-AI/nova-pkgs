/* signals.c -- POSIX signal handling for bash on MinGW-w64 and the UCRT.

   The UCRT delivers its own signals (Ctrl+C as SIGINT, and SIGTERM, SIGBREAK,
   SIGABRT, SIGFPE, SIGILL and SIGSEGV) to one handler each, and resets it
   to the default before it calls it.  The handlers bash installs are kept
   here, the UCRT calls a trampoline that reinstalls itself and runs them,
   and the process's mask holds back what bash blocks until it unblocks it.
   The other signals reach the shell only from itself, by kill or raise of
   its own pid, and SIGPIPE where a write fails because the pipe's reader
   has gone (w32_check_broken_pipe).  A signal whose action is the default
   ends the process with the signal in its exit code's top byte, which
   waitpid reads back as that signal, as busybox-w32 does.

   A copy of the shell that fork.c starts takes the table of handlers and
   the mask, as a forked child does, and registers the handlers with its own
   UCRT, which has none.  What is pending is the process's own, and the
   copy starts with none. */

#include <errno.h>
#include <stdlib.h>
/* Leaves out winsock, whose gethostname takes an int length. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <signal.h>
#include <string.h>
#include <unistd.h>

#include "port.h"

/* Where a signal sits in a process's exit code (proc.c reads it back). */
#define EXIT_SIGNAL_SHIFT 24

typedef void (*handler_t) (int);

static handler_t handlers[NSIG];
static sigset_t blocked;
static sigset_t pending W32_NO_COPY;

/* Set when a handler has run.  Windows runs the one for Ctrl+C on a thread of
   its own while the shell's thread goes on waiting, so a wait that a signal
   ends on POSIX waits for this event too. */
static HANDLE caught W32_NO_COPY;

HANDLE
w32_next_signal (void)
{
  if (caught == 0)
    caught = CreateEventW (0, TRUE, FALSE, 0);
  else
    ResetEvent (caught);
  return caught;
}

static int
valid_signal (int sig)
{
  return sig > 0 && sig < NSIG;
}

static sigset_t
bit (int sig)
{
  return (sigset_t) 1 << sig;
}

/* Whether the UCRT raises SIG itself. */
static int
crt_signal (int sig)
{
  switch (sig)
    {
    case SIGINT:
    case SIGILL:
    case SIGFPE:
    case SIGSEGV:
    case SIGTERM:
    case SIGBREAK:
    case SIGABRT:
      return 1;
    default:
      return 0;
    }
}

static void
deliver (int sig)
{
  handler_t h;

  if (blocked & bit (sig))
    {
      pending |= bit (sig);
      return;
    }
  h = handlers[sig];
  if (h == SIG_IGN)
    return;
  if (h == SIG_DFL)
    {
      if (sig == SIGCHLD)
	return;
      _exit (sig << EXIT_SIGNAL_SHIFT);
    }
  h (sig);
  if (caught)
    SetEvent (caught);
}

static void
trampoline (int sig)
{
  signal (sig, trampoline);
  deliver (sig);
}

/* Register SIG's handler with the UCRT, which raises the signals crt_signal
   names: the trampoline for a handler of bash's, and the UCRT's own
   treatment of the two actions it has. */
static void
register_with_crt (int sig)
{
  handler_t h;

  h = handlers[sig];
  if (crt_signal (sig))
    signal (sig, (h == SIG_DFL || h == SIG_IGN) ? h : trampoline);
}

void
w32_signals_reregister (void)
{
  int sig;

  for (sig = 1; sig < NSIG; sig++)
    if (handlers[sig] != SIG_DFL)
      register_with_crt (sig);
}

/* Deliver what is pending and no longer blocked. */
static void
deliver_pending (void)
{
  int sig;

  for (sig = 1; sig < NSIG; sig++)
    if ((pending & bit (sig)) && !(blocked & bit (sig)))
      {
	pending &= ~bit (sig);
	deliver (sig);
      }
}

int
sigaction (int sig, const struct sigaction *act, struct sigaction *old)
{
  if (!valid_signal (sig) || (act && (sig == SIGKILL) && act->sa_handler != SIG_DFL))
    {
      errno = EINVAL;
      return -1;
    }
  if (old)
    {
      old->sa_handler = handlers[sig];
      old->sa_mask = 0;
      old->sa_flags = 0;
    }
  if (act)
    {
      handlers[sig] = act->sa_handler;
      register_with_crt (sig);
    }
  return 0;
}

int
sigprocmask (int how, const sigset_t *set, sigset_t *old)
{
  if (old)
    *old = blocked;
  if (set)
    switch (how)
      {
      case SIG_BLOCK:
	blocked |= *set;
	break;
      case SIG_UNBLOCK:
	blocked &= ~*set;
	break;
      case SIG_SETMASK:
	blocked = *set;
	break;
      default:
	errno = EINVAL;
	return -1;
      }
  blocked &= ~bit (SIGKILL);
  deliver_pending ();
  return 0;
}

/* The mask is MASK while what is pending under it is delivered.  No
   signal from outside the shell but the UCRT's arrives while it waits, so it
   waits no longer than that. */
int
sigsuspend (const sigset_t *mask)
{
  sigset_t saved;

  saved = blocked;
  blocked = *mask & ~bit (SIGKILL);
  deliver_pending ();
  blocked = saved;
  errno = EINTR;
  return -1;
}

int
sigpending (sigset_t *set)
{
  *set = pending;
  return 0;
}

int
sigemptyset (sigset_t *set)
{
  *set = 0;
  return 0;
}

int
sigfillset (sigset_t *set)
{
  *set = ~(sigset_t) 0;
  return 0;
}

int
sigaddset (sigset_t *set, int sig)
{
  if (!valid_signal (sig))
    {
      errno = EINVAL;
      return -1;
    }
  *set |= bit (sig);
  return 0;
}

int
sigdelset (sigset_t *set, int sig)
{
  if (!valid_signal (sig))
    {
      errno = EINVAL;
      return -1;
    }
  *set &= ~bit (sig);
  return 0;
}

int
sigismember (const sigset_t *set, int sig)
{
  if (!valid_signal (sig))
    {
      errno = EINVAL;
      return -1;
    }
  return (*set & bit (sig)) != 0;
}

/* What each signal is, as glibc describes it. */
char *
strsignal (int sig)
{
  switch (sig)
    {
    case SIGHUP: return (char *) "Hangup";
    case SIGINT: return (char *) "Interrupt";
    case SIGQUIT: return (char *) "Quit";
    case SIGILL: return (char *) "Illegal instruction";
    case SIGTRAP: return (char *) "Trace/breakpoint trap";
    case SIGFPE: return (char *) "Floating point exception";
    case SIGKILL: return (char *) "Killed";
    case SIGUSR1: return (char *) "User defined signal 1";
    case SIGSEGV: return (char *) "Segmentation fault";
    case SIGUSR2: return (char *) "User defined signal 2";
    case SIGPIPE: return (char *) "Broken pipe";
    case SIGALRM: return (char *) "Alarm clock";
    case SIGTERM: return (char *) "Terminated";
    case SIGCHLD: return (char *) "Child exited";
    case SIGBREAK: return (char *) "Break";
    case SIGABRT: return (char *) "Aborted";
    default: return (char *) "Unknown signal";
    }
}

/* The shell's own pid gets the signal at once.  Another process can only
   be asked whether it exists, with signal 0.  One that has ended does not,
   though Windows still opens it while someone has a handle to it, as
   w32_keep_pid has. */
int
kill (pid_t pid, int sig)
{
  HANDLE process;
  DWORD waited;

  if (sig != 0 && !valid_signal (sig))
    {
      errno = EINVAL;
      return -1;
    }
  if (pid == 0 || pid == (pid_t) GetCurrentProcessId ())
    {
      if (sig != 0)
	deliver (sig);
      return 0;
    }
  if (sig != 0)
    {
      errno = ENOSYS;
      return -1;
    }
  process = OpenProcess (SYNCHRONIZE, FALSE, (DWORD) pid);
  if (process == 0)
    {
      errno = ESRCH;
      return -1;
    }
  waited = WaitForSingleObject (process, 0);
  CloseHandle (process);
  if (waited == WAIT_OBJECT_0)
    {
      errno = ESRCH;
      return -1;
    }
  return 0;
}

/* A write to FD has just failed.  POSIX ends a process that writes to a
   pipe whose reader has gone, with SIGPIPE, and where the process ignores
   or blocks the signal the write fails with EPIPE.  Windows sends no
   signal, so the shell delivers it to itself where the failure was a pipe
   with no reader, which the UCRT records in _doserrno as ERROR_NO_DATA or
   ERROR_BROKEN_PIPE, and sets errno to EPIPE for a process that goes on.
   The call has to follow the write, before another call of the UCRT's
   replaces _doserrno. */
void
w32_check_broken_pipe (int fd)
{
  DWORD error;

  error = _doserrno;
  if (error == ERROR_BROKEN_PIPE
      || (error == ERROR_NO_DATA
	  && GetFileType ((HANDLE) _get_osfhandle (fd)) == FILE_TYPE_PIPE))
    {
      deliver (SIGPIPE);
      errno = EPIPE;
    }
}
