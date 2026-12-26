/* proc.c -- processes for bash on MinGW-w64 and the UCRT.

   Windows has no fork.  A program bash runs is started with
   CreateProcess by w32_spawnve, from the shell itself once it has made
   the program's pipes and redirections its own descriptors, and the
   program inherits exactly the descriptors it would on POSIX: those that
   do not close on exec and that the caller does not exclude.  They reach
   it as the UCRT passes descriptors to a child, in STARTUPINFO's
   lpReserved2, and as its standard handles, so a program built on any C
   runtime finds its standard input and output.  The handles it inherits
   are listed, so no other handle of the shell's reaches it.  A copy of the
   shell that fork.c starts is given its descriptors the same way, by the
   same code, and keeps all of them.

   Each process started, a program or a copy, is kept here by its pid until
   waitpid reaps it. */

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
/* Leaves out winsock, whose gethostname takes an int length. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <lmcons.h>
#include <tlhelp32.h>

#include <fcntl.h>
#include <pwd.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/times.h>
#include <sys/wait.h>
#include <unistd.h>

#include "port.h"

extern int w32_append (int);

/* The UCRT's descriptor flags in lpReserved2. */
#define CRT_FOPEN 0x01
#define CRT_FAPPEND 0x20
#define CRT_FPIPE 0x08
#define CRT_FDEV 0x40
#define CRT_FTEXT 0x80

/* WaitForMultipleObjects waits on at most MAXIMUM_WAIT_OBJECTS handles at
   once, one of which is an event that ends the wait: a signal's, or the one
   that ends a thread's.  For more children than the others a thread waits on
   each group of them, and the shell waits on the threads, so this is how many
   unreaped children it may have. */
#define GROUP_CHILDREN (MAXIMUM_WAIT_OBJECTS - 1)
#define MAX_CHILDREN (GROUP_CHILDREN * GROUP_CHILDREN)

/* How long the shell waits before it looks at its children again where it
   cannot have those threads. */
#define GROUPS_RETRY_MS 10

/* How many entries the table of kept pids grows by. */
#define KEPT_GROWTH 64

/* Windows exit codes that mean a signal, as busybox-w32 maps them.  A
   process killed as by a signal exits with the signal in its top byte. */
#define EXIT_ACCESS_VIOLATION 0xC0000005u
#define EXIT_CONTROL_C 0xC000013Au
#define EXIT_SIGNAL_SHIFT 24

/* The most a Windows command line holds, in characters. */
#define MAX_COMMAND_LINE 32767

/* The children belong to the process and not to the shell's memory, so a
   copy of the shell starts with none, as a forked child does. */
static struct child
{
  pid_t pid;
  HANDLE process;
} children[MAX_CHILDREN] W32_NO_COPY;
static int nchildren W32_NO_COPY;

/* The user and system time of the children reaped so far, in 100 ns. */
static ULONGLONG child_user_time W32_NO_COPY, child_system_time W32_NO_COPY;

int
w32_children_full (void)
{
  return nchildren == MAX_CHILDREN;
}

void
w32_child_add (DWORD pid, HANDLE process)
{
  children[nchildren].pid = (pid_t) pid;
  children[nchildren].process = process;
  nchildren++;
}

/* The children whose pids no new process is given, as Windows gives a pid out
   again only once no handle to the process that had it is open.  The table
   belongs to the process, as CHILDREN does. */
static struct child *kept W32_NO_COPY;
static int nkept W32_NO_COPY;

/* Keep the pid of the unreaped child PID until w32_release_pid.  Without the
   memory or the handle for that, a new process can have it once the child is
   reaped. */
void
w32_keep_pid (pid_t pid)
{
  struct child *grown;
  int i;

  if (nkept % KEPT_GROWTH == 0)
    {
      grown = realloc (kept, (nkept + KEPT_GROWTH) * sizeof (*kept));
      if (grown == 0)
	return;
      kept = grown;
    }
  for (i = 0; i < nchildren; i++)
    if (children[i].pid == pid
	&& DuplicateHandle (GetCurrentProcess (), children[i].process, GetCurrentProcess (),
			    &kept[nkept].process, SYNCHRONIZE, FALSE, 0))
      {
	kept[nkept++].pid = pid;
	return;
      }
}

/* Let a new process have PID, if it was kept. */
void
w32_release_pid (pid_t pid)
{
  int i;

  for (i = 0; i < nkept; i++)
    if (kept[i].pid == pid)
      {
	CloseHandle (kept[i].process);
	kept[i] = kept[--nkept];
	return;
      }
}

/* ---------------------------------------------------------------------- */
/* Command lines and environments                                         */
/* ---------------------------------------------------------------------- */

/* A growable byte buffer. */
struct buffer
{
  char *bytes;
  size_t len, size;
};

static int
put (struct buffer *b, const char *s, size_t n)
{
  char *grown;
  size_t want;

  if (b->len + n + 1 > b->size)
    {
      want = (b->size ? b->size * 2 : 256);
      while (want < b->len + n + 1)
	want *= 2;
      grown = realloc (b->bytes, want);
      if (grown == 0)
	return -1;
      b->bytes = grown;
      b->size = want;
    }
  memcpy (b->bytes + b->len, s, n);
  b->len += n;
  b->bytes[b->len] = '\0';
  return 0;
}

static int
put_char (struct buffer *b, char c)
{
  return put (b, &c, 1);
}

/* ARG as the C runtime's argument parser reads it back: quoted when it
   is empty or holds a space, tab or quote, each quote escaped, and the
   backslashes before a quote or the closing quote doubled. */
static int
put_argument (struct buffer *b, const char *arg)
{
  const char *p;
  size_t slashes, i;

  if (*arg && strpbrk (arg, " \t\n\v\"") == 0)
    return put (b, arg, strlen (arg));
  if (put_char (b, '"') < 0)
    return -1;
  slashes = 0;
  for (p = arg; *p; p++)
    {
      if (*p == '\\')
	{
	  slashes++;
	  continue;
	}
      if (*p == '"')
	for (i = 0; i < slashes + 1; i++)
	  if (put_char (b, '\\') < 0)
	    return -1;
      for (i = 0; i < slashes; i++)
	if (put_char (b, '\\') < 0)
	  return -1;
      slashes = 0;
      if (put_char (b, *p) < 0)
	return -1;
    }
  for (i = 0; i < slashes * 2; i++)
    if (put_char (b, '\\') < 0)
      return -1;
  return put_char (b, '"');
}

/* PATH's value as a Windows program reads it, its elements joined with
   ';'.  An element ends at ';', or at ':' unless the ':' ends a drive
   letter at the element's start, as busybox-w32 splits PATH. */
static int
put_path_value (struct buffer *b, const char *value)
{
  const char *p;

  p = value;
  while (*p)
    {
      if (*p != ':' && *p != ';')
	{
	  if (((*p >= 'A' && *p <= 'Z') || (*p >= 'a' && *p <= 'z')) && p[1] == ':')
	    {
	      if (put (b, p, 2) < 0)
		return -1;
	      p += 2;
	    }
	  while (*p && *p != ':' && *p != ';')
	    if (put_char (b, *p++) < 0)
	      return -1;
	}
      if (*p)
	{
	  if (put_char (b, ';') < 0)
	    return -1;
	  p++;
	}
    }
  return 0;
}

/* ENVP as an environment block: each string with its NUL, PATH's value
   respelled for Windows, and a NUL after the last. */
static int
put_environment (struct buffer *b, char *const *envp)
{
  for (; envp && *envp; envp++)
    {
      if (strncmp (*envp, "PATH=", 5) == 0)
	{
	  if (put (b, "PATH=", 5) < 0 || put_path_value (b, *envp + 5) < 0
	      || put (b, "", 1) < 0)
	    return -1;
	}
      else if (put (b, *envp, strlen (*envp) + 1) < 0)
	return -1;
    }
  return put (b, "", 1);
}

/* ---------------------------------------------------------------------- */
/* Spawning                                                               */
/* ---------------------------------------------------------------------- */

/* How many characters TEXT has as Windows counts them, in UTF-16 units. */
static int
windows_length (const char *text)
{
  return MultiByteToWideChar (CP_ACP, 0, text, -1, 0, 0) - 1;
}

/* PATH with backslashes, and .exe added where PATH names no file and has
   no extension of its own, as an interpreter line names a program. */
static char *
application_name (const char *path)
{
  char *name, *p, *base;
  size_t len;

  len = strlen (path);
  name = malloc (len + 5);
  if (name == 0)
    return 0;
  memcpy (name, path, len + 1);
  for (p = name; *p; p++)
    if (*p == '/')
      *p = '\\';
  if (GetFileAttributesA (name) == INVALID_FILE_ATTRIBUTES)
    {
      base = strrchr (name, '\\');
      if (strchr (base ? base : name, '.') == 0)
	strcat (name, ".exe");
    }
  return name;
}

static void
close_handles (HANDLE *handles, int n)
{
  int i;

  for (i = 0; i < n; i++)
    if (handles[i] != INVALID_HANDLE_VALUE)
      CloseHandle (handles[i]);
}

/* The descriptors of a process as it is told of them, and the handles it
   inherits.  Each open descriptor that KIND passes is duplicated as an
   inheritable handle, which goes in lpReserved2 with the flags the UCRT
   reads, and in the list of handles the process inherits, so that no other
   handle of the shell's reaches it.  EXTRA holds NEXTRA more inheritable
   handles for that list.  Returns 0, or -1 with errno set and nothing made. */
int
w32_launch_open (struct launch *launch, enum launch_kind kind,
		 const unsigned char *exclude, int nexclude,
		 const HANDLE *extra, int nextra)
{
  int fd, mode;
  intptr_t os;
  DWORD type;
  SIZE_T size;
  int i;

  if (nextra < 0 || nextra > LAUNCH_EXTRA_HANDLES)
    {
      errno = EINVAL;
      return -1;
    }
  launch->nfds = 0;
  launch->ninherited = 0;
  for (fd = 0; fd < W32_MAX_FDS; fd++)
    {
      launch->handles[fd] = INVALID_HANDLE_VALUE;
      launch->flags[fd] = 0;
      os = _get_osfhandle (fd);
      if (os == -1)
	continue;
      if (kind == LAUNCH_EXEC && (w32_cloexec (fd) || (fd < nexclude && exclude[fd])))
	continue;
      if (!DuplicateHandle (GetCurrentProcess (), (HANDLE) os, GetCurrentProcess (),
			    &launch->handles[fd], 0, TRUE, DUPLICATE_SAME_ACCESS))
	{
	  launch->handles[fd] = INVALID_HANDLE_VALUE;
	  continue;
	}
      launch->inherited[launch->ninherited++] = launch->handles[fd];
      type = GetFileType ((HANDLE) os) & ~FILE_TYPE_REMOTE;
      mode = _setmode (fd, O_BINARY);
      if (mode != -1)
	_setmode (fd, mode);
      launch->flags[fd] = CRT_FOPEN
	| (type == FILE_TYPE_PIPE ? CRT_FPIPE : 0)
	| (type == FILE_TYPE_CHAR ? CRT_FDEV : 0)
	| (w32_append (fd) ? CRT_FAPPEND : 0)
	| (mode == O_TEXT ? CRT_FTEXT : 0);
      launch->nfds = fd + 1;
    }
  for (i = 0; i < nextra; i++)
    launch->inherited[launch->ninherited++] = extra[i];

  /* lpReserved2: the count, a flag byte for each descriptor, then each
     descriptor's handle, unaligned. */
  memcpy (launch->reserved, &launch->nfds, sizeof (int));
  memcpy (launch->reserved + sizeof (int), launch->flags, launch->nfds);
  memcpy (launch->reserved + sizeof (int) + launch->nfds, launch->handles,
	  launch->nfds * sizeof (HANDLE));
  launch->reserved_bytes = (WORD) (sizeof (int) + launch->nfds * (1 + sizeof (HANDLE)));
  for (i = 0; i < 3; i++)
    launch->standard[i] = launch->nfds > i ? launch->handles[i] : INVALID_HANDLE_VALUE;

  /* The handle list that keeps every other handle from the process needs
     the extended form of STARTUPINFO; with no handle to inherit, the
     process inherits none and the plain form does. */
  launch->attribute_list = 0;
  if (launch->ninherited > 0)
    {
      size = 0;
      if (InitializeProcThreadAttributeList (0, 1, 0, &size)
	  || GetLastError () != ERROR_INSUFFICIENT_BUFFER
	  || size > sizeof (launch->attributes))
	{
	  errno = ENOMEM;
	  goto fail;
	}
      launch->attribute_list = (LPPROC_THREAD_ATTRIBUTE_LIST) launch->attributes;
      if (!InitializeProcThreadAttributeList (launch->attribute_list, 1, 0, &size))
	{
	  errno = w32_errno_from_error (GetLastError ());
	  goto fail;
	}
      if (!UpdateProcThreadAttribute (launch->attribute_list, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST,
				      launch->inherited, launch->ninherited * sizeof (HANDLE), 0, 0))
	{
	  errno = w32_errno_from_error (GetLastError ());
	  DeleteProcThreadAttributeList (launch->attribute_list);
	  goto fail;
	}
    }
  return 0;

fail:
  launch->attribute_list = 0;
  close_handles (launch->handles, W32_MAX_FDS);
  return -1;
}

void
w32_launch_close (struct launch *launch)
{
  if (launch->attribute_list)
    DeleteProcThreadAttributeList (launch->attribute_list);
  close_handles (launch->handles, W32_MAX_FDS);
}

/* Start PATH with ARGV and ENVP, giving it the shell's descriptors but
   those that close on exec and those EXCLUDE marks, a byte for each of
   the first NEXCLUDE descriptors, as bash's fd_bitmap holds them.
   Returns its pid, or -1 with errno set. */
pid_t
w32_spawnve (const char *path, char *const *argv, char *const *envp,
	     const unsigned char *exclude, int nexclude)
{
  struct buffer command = { 0, 0, 0 }, environment = { 0, 0, 0 };
  struct launch launch;
  STARTUPINFOEXA si;
  PROCESS_INFORMATION pi;
  char *const *a;
  char *app;
  int saved;
  pid_t pid;
  BOOL ok;

  if (w32_children_full ())
    {
      errno = EAGAIN;
      return -1;
    }

  for (a = argv; a && *a; a++)
    if ((a != argv && put_char (&command, ' ') < 0) || put_argument (&command, *a) < 0)
      goto nomem;
  if (windows_length (command.bytes) >= MAX_COMMAND_LINE)
    {
      free (command.bytes);
      errno = E2BIG;
      return -1;
    }
  if (put_environment (&environment, envp) < 0)
    goto nomem;
  app = application_name (path);
  if (app == 0)
    goto nomem;

  /* What has been written through stdio reaches the descriptors before
     the program writes to them. */
  fflush (0);

  if (w32_launch_open (&launch, LAUNCH_EXEC, exclude, nexclude, 0, 0) != 0)
    {
      saved = errno;
      free (app);
      free (command.bytes);
      free (environment.bytes);
      errno = saved;
      return -1;
    }

  memset (&si, 0, sizeof (si));
  si.StartupInfo.cb = launch.ninherited > 0 ? sizeof (si) : sizeof (si.StartupInfo);
  si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
  si.StartupInfo.hStdInput = launch.standard[0];
  si.StartupInfo.hStdOutput = launch.standard[1];
  si.StartupInfo.hStdError = launch.standard[2];
  si.StartupInfo.cbReserved2 = launch.reserved_bytes;
  si.StartupInfo.lpReserved2 = launch.reserved;
  si.lpAttributeList = launch.attribute_list;

  ok = CreateProcessA (app, command.bytes, 0, 0, launch.ninherited > 0,
		       launch.ninherited > 0 ? EXTENDED_STARTUPINFO_PRESENT : 0,
		       environment.bytes, 0, &si.StartupInfo, &pi);
  saved = ok ? 0 : w32_errno_from_error (GetLastError ());
  /* Windows says of a path too long for it that there is no such path. */
  if (saved == ENOENT && windows_length (app) >= MAX_PATH)
    saved = ENAMETOOLONG;

  w32_launch_close (&launch);
  free (app);
  free (command.bytes);
  free (environment.bytes);

  if (!ok)
    {
      errno = saved;
      return -1;
    }
  CloseHandle (pi.hThread);
  pid = (pid_t) pi.dwProcessId;
  w32_child_add (pi.dwProcessId, pi.hProcess);
  return pid;

nomem:
  free (command.bytes);
  free (environment.bytes);
  errno = ENOMEM;
  return -1;
}

/* ---------------------------------------------------------------------- */
/* Waiting                                                                */
/* ---------------------------------------------------------------------- */

/* A Windows exit code as a wait status, as busybox-w32 maps it: an access
   violation as SIGSEGV, Ctrl+C as SIGINT, a signal in the top byte as that
   signal, and otherwise the low byte, or 255 where the low byte is 0 and
   the code is not. */
static int
exit_status (DWORD code)
{
  DWORD sig;
  int status;

  if (code == EXIT_ACCESS_VIOLATION)
    return SIGSEGV;
  if (code == EXIT_CONTROL_C)
    return SIGINT;
  sig = code >> EXIT_SIGNAL_SHIFT;
  if (sig != 0 && code == sig << EXIT_SIGNAL_SHIFT && sig < NSIG)
    return (int) sig;
  status = code & 0xff;
  if (code != 0 && status == 0)
    status = 255;
  return status << 8;
}

/* The exit code of a shell that stands in for a program that ended with
   STATUS, which exit_status reads as STATUS again: for SIGSEGV Windows' own,
   whose low byte is not 0, so that a program that keeps no more of the code
   does not take it for success.  SIGINT alone gives a plain status, 130: a
   shell takes a child that SIGINT ended for an interrupt of its own, and
   Windows sends Ctrl+C to every shell that is to have it. */
int
w32_exit_code (int status)
{
  if (!WIFSIGNALED (status))
    return WEXITSTATUS (status);
  switch (WTERMSIG (status))
    {
    case SIGSEGV:
      return (int) EXIT_ACCESS_VIOLATION;
    case SIGINT:
      return 128 + SIGINT;
    default:
      return WTERMSIG (status) << EXIT_SIGNAL_SHIFT;
    }
}

static ULONGLONG
filetime (FILETIME t)
{
  return ((ULONGLONG) t.dwHighDateTime << 32) | t.dwLowDateTime;
}

/* Reap the child at INDEX, which has exited. */
static pid_t
reap (int index, int *status)
{
  FILETIME created, exited, kernel, user;
  DWORD code;
  pid_t pid;

  pid = children[index].pid;
  if (!GetExitCodeProcess (children[index].process, &code))
    code = 255;
  if (GetProcessTimes (children[index].process, &created, &exited, &kernel, &user))
    {
      child_user_time += filetime (user);
      child_system_time += filetime (kernel);
    }
  CloseHandle (children[index].process);
  children[index] = children[--nchildren];
  if (status)
    *status = exit_status (code);
  return pid;
}

/* The children one thread waits on, after the event that ends its wait. */
struct wait_group
{
  HANDLE handles[MAXIMUM_WAIT_OBJECTS];
  DWORD count;
};

static DWORD WINAPI
wait_for_group (LPVOID arg)
{
  struct wait_group *group;

  group = arg;
  return WaitForMultipleObjects (group->count, group->handles, FALSE, INFINITE);
}

/* Wait until one of the children has exited, however many there are, or
   CAUGHT is set, or, where Windows has no thread or event to give, for a
   moment: bash takes any failure of waitpid but EINTR and ECHILD for a defect
   of its own.  The threads this starts have ended when it returns, so fork
   finds the shell with the one thread it copies. */
static void
wait_for_groups (HANDLE caught)
{
  struct wait_group groups[GROUP_CHILDREN];
  HANDLE threads[MAXIMUM_WAIT_OBJECTS], stop;
  DWORD ngroups, nthreads, i;
  int child;

  stop = CreateEventW (0, TRUE, FALSE, 0);
  if (stop == 0)
    {
      Sleep (GROUPS_RETRY_MS);
      return;
    }
  ngroups = 0;
  for (child = 0; child < nchildren; child++)
    {
      if (child % GROUP_CHILDREN == 0)
	{
	  groups[ngroups].handles[0] = stop;
	  groups[ngroups++].count = 1;
	}
      groups[ngroups - 1].handles[groups[ngroups - 1].count++] = children[child].process;
    }
  for (nthreads = 0; nthreads < ngroups; nthreads++)
    {
      threads[nthreads] = CreateThread (0, 0, wait_for_group, &groups[nthreads], 0, 0);
      if (threads[nthreads] == 0)
	break;
    }
  if (nthreads == ngroups)
    {
      threads[nthreads] = caught;
      WaitForMultipleObjects (nthreads + (caught != 0), threads, FALSE, INFINITE);
    }
  else
    Sleep (GROUPS_RETRY_MS);
  SetEvent (stop);
  if (nthreads > 0)
    WaitForMultipleObjects (nthreads, threads, TRUE, INFINITE);
  for (i = 0; i < nthreads; i++)
    CloseHandle (threads[i]);
  CloseHandle (stop);
}

/* Find a child that has exited, waiting for one for TIMEOUT where they fit
   one call.  Returns its index, nchildren if there is none, or -1 with errno
   set, which is EINTR once CAUGHT is set. */
static int
exited_child (DWORD timeout, HANDLE caught)
{
  HANDLE handles[MAXIMUM_WAIT_OBJECTS];
  DWORD count, r;
  int first;

  for (first = 0; first < nchildren; first += count)
    {
      for (count = 0; count < GROUP_CHILDREN && first + (int) count < nchildren; count++)
	handles[count] = children[first + count].process;
      handles[count] = caught;
      r = WaitForMultipleObjects (count + (caught != 0), handles, FALSE,
				  nchildren > GROUP_CHILDREN ? 0 : timeout);
      if (r < WAIT_OBJECT_0 + count)
	return first + (r - WAIT_OBJECT_0);
      if (r == WAIT_FAILED)
	{
	  errno = EINVAL;
	  return -1;
	}
    }
  if (caught && WaitForSingleObject (caught, 0) == WAIT_OBJECT_0)
    {
      errno = EINTR;
      return -1;
    }
  return nchildren;
}

/* A signal that is caught ends the wait, as on POSIX, unless a child has
   exited too. */
pid_t
waitpid (pid_t pid, int *status, int options)
{
  HANDLE caught, handles[2];
  DWORD timeout, r;
  int i;

  timeout = (options & WNOHANG) ? 0 : INFINITE;
  caught = timeout ? w32_next_signal () : 0;
  if (pid > 0)
    {
      for (i = 0; i < nchildren; i++)
	if (children[i].pid == pid)
	  break;
      if (i == nchildren)
	{
	  errno = ECHILD;
	  return -1;
	}
      handles[0] = children[i].process;
      handles[1] = caught;
      r = WaitForMultipleObjects (1 + (caught != 0), handles, FALSE, timeout);
      if (r == WAIT_TIMEOUT)
	return 0;
      if (r != WAIT_OBJECT_0)
	{
	  errno = (r == WAIT_OBJECT_0 + 1) ? EINTR : EINVAL;
	  return -1;
	}
      return reap (i, status);
    }

  /* Any child: the shell has no process groups. */
  if (nchildren == 0)
    {
      errno = ECHILD;
      return -1;
    }
  i = exited_child (timeout, caught);
  while (i == nchildren && timeout == INFINITE)
    {
      wait_for_groups (caught);
      i = exited_child (0, caught);
    }
  if (i < 0)
    return -1;
  return (i == nchildren) ? 0 : reap (i, status);
}

pid_t
wait (int *status)
{
  return waitpid (-1, status, 0);
}

/* ---------------------------------------------------------------------- */
/* Ids and the password database                                          */
/* ---------------------------------------------------------------------- */

static char executable_path[MAX_PATH * 4];

/* The running program's path, with forward slashes. */
char *
w32_executable_path (void)
{
  DWORD len;
  char *p;

  if (executable_path[0] == '\0')
    {
      len = GetModuleFileNameA (0, executable_path, sizeof (executable_path));
      if (len == 0 || len == sizeof (executable_path))
	{
	  executable_path[0] = '\0';
	  return (char *) "bash";
	}
      for (p = executable_path; *p; p++)
	if (*p == '\\')
	  *p = '/';
    }
  return executable_path;
}

pid_t
getppid (void)
{
  PROCESSENTRY32W entry;
  HANDLE snapshot;
  DWORD self;
  pid_t parent;

  self = GetCurrentProcessId ();
  parent = 1;
  snapshot = CreateToolhelp32Snapshot (TH32CS_SNAPPROCESS, 0);
  if (snapshot == INVALID_HANDLE_VALUE)
    return parent;
  entry.dwSize = sizeof (entry);
  if (Process32FirstW (snapshot, &entry))
    do
      if (entry.th32ProcessID == self)
	{
	  parent = (pid_t) entry.th32ParentProcessID;
	  break;
	}
    while (Process32NextW (snapshot, &entry));
  CloseHandle (snapshot);
  return parent;
}

pid_t
getpgrp (void)
{
  return (pid_t) GetCurrentProcessId ();
}

int
setpgid (pid_t pid, pid_t pgid)
{
  (void) pid;
  (void) pgid;
  errno = ENOSYS;
  return -1;
}

uid_t getuid (void) { return W32_ID; }
uid_t geteuid (void) { return W32_ID; }
gid_t getgid (void) { return W32_ID; }
gid_t getegid (void) { return W32_ID; }

int
setuid (uid_t id)
{
  if (id == W32_ID)
    return 0;
  errno = EPERM;
  return -1;
}

int
setgid (gid_t id)
{
  if (id == W32_ID)
    return 0;
  errno = EPERM;
  return -1;
}

int
getgroups (int size, gid_t *list)
{
  if (size == 0)
    return 1;
  if (size < 1)
    {
      errno = EINVAL;
      return -1;
    }
  list[0] = W32_ID;
  return 1;
}

static struct passwd user;
static char user_name[3 * UNLEN + 1];
static char user_home[MAX_PATH * 4];
static char user_shell[MAX_PATH * 4];
static int pwent_done;

/* A copy of VALUE in BUF of SIZE bytes, with forward slashes. */
static char *
slashed (char *buf, size_t size, const char *value)
{
  char *p;

  strncpy (buf, value, size - 1);
  buf[size - 1] = '\0';
  for (p = buf; *p; p++)
    if (*p == '\\')
      *p = '/';
  return buf;
}

static struct passwd *
current_user (void)
{
  DWORD len;
  const char *home;

  if (user.pw_name)
    return &user;
  len = sizeof (user_name);
  if (!GetUserNameA (user_name, &len))
    strcpy (user_name, "user");
  home = getenv ("HOME");
  if (home == 0)
    home = getenv ("USERPROFILE");
  slashed (user_home, sizeof (user_home), home ? home : "C:/");
  slashed (user_shell, sizeof (user_shell), w32_executable_path ());
  user.pw_name = user_name;
  user.pw_passwd = (char *) "*";
  user.pw_uid = W32_ID;
  user.pw_gid = W32_ID;
  user.pw_gecos = user_name;
  user.pw_dir = user_home;
  user.pw_shell = user_shell;
  return &user;
}

struct passwd *
getpwuid (uid_t id)
{
  return id == W32_ID ? current_user () : 0;
}

struct passwd *
getpwnam (const char *name)
{
  struct passwd *pw;

  pw = current_user ();
  return strcasecmp (name, pw->pw_name) == 0 ? pw : 0;
}

struct passwd *
getpwent (void)
{
  if (pwent_done)
    return 0;
  pwent_done = 1;
  return current_user ();
}

void setpwent (void) { pwent_done = 0; }
void endpwent (void) { pwent_done = 0; }

/* ---------------------------------------------------------------------- */
/* Times and memory                                                       */
/* ---------------------------------------------------------------------- */

/* 100 ns intervals in a clock() tick. */
#define FILETIME_PER_TICK (10000000 / CLOCKS_PER_SEC)

clock_t
times (struct tms *t)
{
  FILETIME created, exited, kernel, user_time;

  if (GetProcessTimes (GetCurrentProcess (), &created, &exited, &kernel, &user_time))
    {
      t->tms_utime = (clock_t) (filetime (user_time) / FILETIME_PER_TICK);
      t->tms_stime = (clock_t) (filetime (kernel) / FILETIME_PER_TICK);
    }
  else
    t->tms_utime = t->tms_stime = 0;
  t->tms_cutime = (clock_t) (child_user_time / FILETIME_PER_TICK);
  t->tms_cstime = (clock_t) (child_system_time / FILETIME_PER_TICK);
  return clock ();
}

/* bash's malloc takes its memory from sbrk.  The break moves through the
   heap of the shell region (fork.c), whose pages are committed as it grows
   and released as it shrinks, and which a copy of the shell finds at the
   same addresses with the same contents. */
static char *heap_break;

void *
sbrk (ptrdiff_t increment)
{
  char *heap, *old, *want;
  SIZE_T size;

  heap = w32_shell_heap (&size);
  if (heap == 0)
    {
      errno = ENOMEM;
      return (void *) -1;
    }
  if (heap_break == 0)
    heap_break = heap;
  old = heap_break;
  if ((increment > 0 && (SIZE_T) increment > (SIZE_T) (heap + size - heap_break))
      || (increment < 0 && (SIZE_T) -increment > (SIZE_T) (heap_break - heap)))
    {
      errno = ENOMEM;
      return (void *) -1;
    }
  want = heap_break + increment;
  if (w32_shell_heap_commit ((SIZE_T) (want - heap)) != 0)
    return (void *) -1;
  heap_break = want;
  return old;
}
