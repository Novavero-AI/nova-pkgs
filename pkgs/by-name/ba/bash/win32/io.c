/* io.c -- descriptors and files for bash on MinGW-w64 and the UCRT.

   The UCRT keeps a descriptor's open flags and its Windows handle, but not
   the two things POSIX adds that a spawned program depends on: whether the
   descriptor closes on exec, and whether writes append.  The table here
   keeps both for every descriptor bash opens or duplicates, so that
   w32_spawnve can hand a program exactly the descriptors it would inherit
   on POSIX, each appending as it did here.

   Every file opens in binary mode: bash reads and writes bytes, and a
   script's output is the same on Windows as elsewhere.  A console is in
   text mode, since a line typed there ends in CR LF, and NUL with it, which
   _isatty takes for one and which has nothing to convert.  Every file also
   opens with the sharing POSIX gives, which includes deleting and renaming
   it while a descriptor holds it open.  The UCRT's open leaves that out, and
   bash unlinks the file of a here-document or a ${ command; } while it
   holds the file open.

   bash asks for a stdout and a stderr that send out each line as it ends,
   and counts on it where it puts a redirection back without flushing
   stderr.  The UCRT buffers a stream in full when asked for that, and writes
   a stream with no buffer, as it starts stderr, one character at a time.
   So the calls that write to a stream go through w32_end_line, which sends
   out a line in one write. */

/* Declares rand_s, which w32_mkstemp draws its names from. */
#define _CRT_RAND_S

#include <errno.h>
#include <limits.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
/* Leaves out winsock, whose gethostname takes an int length. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <dirent.h>
#include <fcntl.h>
#include <sys/select.h>
#include <sys/stat.h>
#include <termios.h>
#include <unistd.h>

#include "port.h"

#undef close
#undef dup
#undef dup2
#undef pipe
#undef lseek
#undef access
#undef getcwd
#undef open
#undef stat
#undef lstat
#undef fstat
#undef mkdir

/* The size the UCRT gives a pipe's buffer when bash makes one. */
#define PIPE_BUFFER_BYTES 65536

/* What stderr holds of a line that has not ended, which bash's own buffer
   for it holds too. */
#define STDERR_BUFFER_BYTES 2016

/* How many bytes of a file say whether it is a program: "#!" or "MZ". */
#define MAGIC_BYTES 2

/* What other opens of a file are allowed while a descriptor holds it: all
   of them, deleting and renaming included. */
#define OPEN_SHARE_MODE (FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE)

/* A temporary file's template ends in TEMP_NAME_SUFFIX, which w32_mkstemp
   replaces with as many characters of TEMP_NAME_LETTERS. */
#define TEMP_NAME_SUFFIX "XXXXXX"
#define TEMP_NAME_SUFFIX_LEN (sizeof (TEMP_NAME_SUFFIX) - 1)
#define TEMP_NAME_LETTERS \
  "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
#define TEMP_NAME_LETTER_COUNT (sizeof (TEMP_NAME_LETTERS) - 1)

/* How many names w32_mkstemp tries.  Each is one of 62^6, so a name that
   exists is another process's file and the next try finds a free one; the
   bound stops a directory that answers EEXIST for every name. */
#define TEMP_NAME_TRIES 100

/* A descriptor's flags beyond the UCRT's own. */
#define FD_FLAG_CLOEXEC 0x1
#define FD_FLAG_APPEND 0x2

static unsigned char fd_flags[W32_MAX_FDS];

static int
valid_fd (int fd)
{
  return fd >= 0 && fd < W32_MAX_FDS;
}

/* FD, a descriptor the UCRT has just made, with FLAGS in the table, or -1
   where the UCRT made none.  One the table has no room for is closed, with
   errno EMFILE: no program and no copy of the shell would be given it. */
static int
new_fd (int fd, int flags)
{
  if (fd < 0)
    return -1;
  if (!valid_fd (fd))
    {
      _close (fd);
      errno = EMFILE;
      return -1;
    }
  fd_flags[fd] = flags;
  return fd;
}

/* Whether FD closes when a program is spawned. */
int
w32_cloexec (int fd)
{
  return valid_fd (fd) && (fd_flags[fd] & FD_FLAG_CLOEXEC);
}

/* Whether writes to FD append. */
int
w32_append (int fd)
{
  return valid_fd (fd) && (fd_flags[fd] & FD_FLAG_APPEND);
}

/* The names POSIX gives devices, as Windows names them, or 0 for a name
   that is not one.  /dev/stdin, /dev/stdout, /dev/stderr and /dev/fd/N are
   descriptors, which w32_open duplicates instead. */
static const char *
device_name (const char *path)
{
  if (strcmp (path, "/dev/null") == 0)
    return "NUL";
  if (strcmp (path, "/dev/tty") == 0)
    return "CON";
  return 0;
}

/* The descriptor a /dev/fd/N, /dev/stdin, /dev/stdout or /dev/stderr
   path names, or -1 for any other path. */
static int
device_fd (const char *path)
{
  char *end;
  long n;

  if (strcmp (path, "/dev/stdin") == 0)
    return 0;
  if (strcmp (path, "/dev/stdout") == 0)
    return 1;
  if (strcmp (path, "/dev/stderr") == 0)
    return 2;
  if (strncmp (path, "/dev/fd/", 8) != 0 || path[8] < '0' || path[8] > '9')
    return -1;
  errno = 0;
  n = strtol (path + 8, &end, 10);
  if (*end != '\0' || errno != 0 || n >= W32_MAX_FDS)
    return -1;
  return (int) n;
}

/* The mask the UCRT applies to the mode of a file it creates, as w32_umask
   set it. */
static int
current_umask (void)
{
  int mask;

  mask = _umask (0);
  _umask (mask);
  return mask;
}

/* The errno that a Windows error code stands for. */
int
w32_errno_from_error (DWORD error)
{
  switch (error)
    {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
    case ERROR_INVALID_NAME:
    case ERROR_BAD_PATHNAME:
    case ERROR_INVALID_DRIVE:
    case ERROR_BAD_NETPATH:
    case ERROR_BAD_NET_NAME:
      return ENOENT;
    case ERROR_ACCESS_DENIED:
    case ERROR_SHARING_VIOLATION:
      return EACCES;
    case ERROR_FILE_EXISTS:
    case ERROR_ALREADY_EXISTS:
      return EEXIST;
    case ERROR_TOO_MANY_OPEN_FILES:
      return EMFILE;
    case ERROR_DISK_FULL:
      return ENOSPC;
    case ERROR_BAD_EXE_FORMAT:
    case ERROR_EXE_MACHINE_TYPE_MISMATCH:
      return ENOEXEC;
    case ERROR_NOT_ENOUGH_MEMORY:
    case ERROR_OUTOFMEMORY:
      return ENOMEM;
    case ERROR_FILENAME_EXCED_RANGE:
      return E2BIG;
    default:
      return EINVAL;
    }
}

/* Open PATH as the UCRT's _open does for FLAGS, with ATTRIBUTES for a file
   it creates, but with OPEN_SHARE_MODE: no other open, delete or rename of
   the file fails for this descriptor.  The descriptor is binary, is not
   inherited by a program the UCRT starts, and appends where FLAGS says and
   the file is on a disk, as _open has it.  FLAGS beyond the access mode,
   O_CREAT, O_EXCL, O_TRUNC and O_APPEND, O_NONBLOCK among them, have no
   effect.  Returns the descriptor, or -1 with errno set. */
static int
open_shared (const char *path, int flags, DWORD attributes)
{
  DWORD desired_access, disposition;
  int fd, crt_flags;
  HANDLE handle;

  switch (flags & O_ACCMODE)
    {
    case O_RDONLY:
      desired_access = GENERIC_READ;
      break;
    case O_WRONLY:
      desired_access = GENERIC_WRITE;
      break;
    case O_RDWR:
      desired_access = GENERIC_READ | GENERIC_WRITE;
      break;
    default:
      errno = EINVAL;
      return -1;
    }

  /* O_EXCL means nothing without O_CREAT. */
  if ((flags & O_CREAT) == 0)
    disposition = (flags & O_TRUNC) ? TRUNCATE_EXISTING : OPEN_EXISTING;
  else if (flags & O_EXCL)
    disposition = CREATE_NEW;
  else
    disposition = (flags & O_TRUNC) ? CREATE_ALWAYS : OPEN_ALWAYS;

  handle = CreateFileA (path, desired_access, OPEN_SHARE_MODE, 0,
			disposition, attributes, 0);
  if (handle == INVALID_HANDLE_VALUE)
    {
      errno = w32_errno_from_error (GetLastError ());
      return -1;
    }

  crt_flags = O_BINARY | O_NOINHERIT;
  if ((flags & O_APPEND) && GetFileType (handle) == FILE_TYPE_DISK)
    crt_flags |= O_APPEND;
  fd = _open_osfhandle ((intptr_t) handle, crt_flags);
  if (fd < 0)
    {
      CloseHandle (handle);
      return -1;
    }
  return new_fd (fd, (flags & O_APPEND) ? FD_FLAG_APPEND : 0);
}

/* A file open creates is read-only where its mode, less the mask, gives the
   owner no write, as the UCRT makes it. */
static DWORD
created_attributes (int flags, int mode)
{
  if ((flags & O_CREAT) && ((mode & ~current_umask ()) & S_IWUSR) == 0)
    return FILE_ATTRIBUTE_READONLY;
  return FILE_ATTRIBUTE_NORMAL;
}

int
w32_open (const char *path, int flags, ...)
{
  va_list ap;
  int mode, fd;
  const char *device;

  mode = 0;
  if (flags & O_CREAT)
    {
      va_start (ap, flags);
      mode = va_arg (ap, int);
      va_end (ap);
    }

  fd = device_fd (path);
  if (fd >= 0)
    return w32_dup (fd);

  device = device_name (path);
  fd = open_shared (device ? device : path, flags,
		    created_attributes (flags, mode));
  if (fd >= 0 && _isatty (fd))
    _setmode (fd, O_TEXT);
  return fd;
}

/* mkstemp: replace the TEMP_NAME_SUFFIX that ends NAME with letters and
   digits that name no file, create the file and open it for reading and
   writing.  The caller may unlink the file while it holds it open, as bash
   does with the file of a ${ command; }.  The file is not read-only, whatever
   the mask, as Windows refuses to delete a read-only file. */
int
w32_mkstemp (char *name)
{
  size_t len, i;
  int tries, fd, error;
  unsigned int bits;

  len = name ? strlen (name) : 0;
  if (len < TEMP_NAME_SUFFIX_LEN
      || memcmp (name + len - TEMP_NAME_SUFFIX_LEN, TEMP_NAME_SUFFIX,
		 TEMP_NAME_SUFFIX_LEN) != 0)
    {
      errno = EINVAL;
      return -1;
    }

  for (tries = 0; tries < TEMP_NAME_TRIES; tries++)
    {
      for (i = len - TEMP_NAME_SUFFIX_LEN; i < len; i++)
	{
	  error = rand_s (&bits);
	  if (error != 0)
	    {
	      errno = error;
	      return -1;
	    }
	  name[i] = TEMP_NAME_LETTERS[bits % TEMP_NAME_LETTER_COUNT];
	}
      fd = open_shared (name, O_RDWR | O_CREAT | O_EXCL, FILE_ATTRIBUTE_NORMAL);
      if (fd >= 0 || errno != EEXIST)
	return fd;
    }
  errno = EEXIST;
  return -1;
}

int
w32_close (int fd)
{
  int r;

  r = _close (fd);
  if (r == 0 && valid_fd (fd))
    fd_flags[fd] = 0;
  return r;
}

/* A duplicate keeps whether writes append and, as POSIX has it, does not
   close on exec. */
int
w32_dup (int fd)
{
  return new_fd (_dup (fd), w32_append (fd) ? FD_FLAG_APPEND : 0);
}

/* The UCRT's _dup2 answers 0, where POSIX's answers the new descriptor, and
   takes a descriptor the table has no room for. */
int
w32_dup2 (int from, int to)
{
  if (!valid_fd (to))
    {
      errno = EBADF;
      return -1;
    }
  if (from == to)
    return (_get_osfhandle (from) == -1) ? -1 : to;
  if (_dup2 (from, to) != 0)
    return -1;
  fd_flags[to] = w32_append (from) ? FD_FLAG_APPEND : 0;
  return to;
}

int
w32_pipe (int fds[2])
{
  if (_pipe (fds, PIPE_BUFFER_BYTES, O_BINARY | O_NOINHERIT) != 0)
    return -1;
  if (new_fd (fds[0], 0) < 0)
    {
      _close (fds[1]);
      return -1;
    }
  if (new_fd (fds[1], 0) < 0)
    {
      w32_close (fds[0]);
      errno = EMFILE;
      return -1;
    }
  return 0;
}

/* A pipe has no position, which bash finds out with lseek before it reads:
   from a pipe it takes a byte at a time, and leaves what follows a command
   or a line for the next reader.  The UCRT's lseek succeeds on one. */
off_t
w32_lseek (int fd, off_t offset, int whence)
{
  if (valid_fd (fd) && GetFileType ((HANDLE) _get_osfhandle (fd)) == FILE_TYPE_PIPE)
    {
      errno = ESPIPE;
      return -1;
    }
  return _lseeki64 (fd, offset, whence);
}

int
fcntl (int fd, int cmd, ...)
{
  va_list ap;
  int arg, nfd, flags;

  va_start (ap, cmd);
  arg = (cmd == F_GETFD || cmd == F_GETFL) ? 0 : va_arg (ap, int);
  va_end (ap);

  if (!valid_fd (fd) || _get_osfhandle (fd) == -1)
    {
      errno = EBADF;
      return -1;
    }

  switch (cmd)
    {
    case F_DUPFD:
      /* The lowest free descriptor at or above ARG, found by duplicating
	 until one is, as POSIX's F_DUPFD chooses it. */
      {
	int held[W32_MAX_FDS];
	int n, i;

	if (arg < 0 || arg >= W32_MAX_FDS)
	  {
	    errno = EINVAL;
	    return -1;
	  }
	n = 0;
	while ((nfd = w32_dup (fd)) >= 0 && nfd < arg)
	  held[n++] = nfd;
	for (i = 0; i < n; i++)
	  w32_close (held[i]);
	return nfd;
      }
    case F_GETFD:
      return w32_cloexec (fd) ? FD_CLOEXEC : 0;
    case F_SETFD:
      if (arg & FD_CLOEXEC)
	fd_flags[fd] |= FD_FLAG_CLOEXEC;
      else
	fd_flags[fd] &= ~FD_FLAG_CLOEXEC;
      return 0;
    case F_GETFL:
      flags = O_RDWR;
      if (w32_append (fd))
	flags |= O_APPEND;
      return flags;
    case F_SETFL:
      if (arg & O_APPEND)
	fd_flags[fd] |= FD_FLAG_APPEND;
      else
	fd_flags[fd] &= ~FD_FLAG_APPEND;
      return 0;
    default:
      errno = EINVAL;
      return -1;
    }
}

int
getdtablesize (void)
{
  return W32_MAX_FDS;
}

/* How long select sleeps between two looks: Windows has nothing to wait on
   for data in a pipe. */
#define SELECT_POLL_MS 10

/* Whether a read of FD would return at once.  A pipe that has an error, its
   writers' end among them, leaves it to the read to report.  Of a console
   Windows does not say whether a line has been typed, so none has. */
static int
readable (int fd)
{
  HANDLE handle;
  DWORD available, mode;

  handle = (HANDLE) _get_osfhandle (fd);
  if (GetFileType (handle) == FILE_TYPE_PIPE)
    return !PeekNamedPipe (handle, 0, 0, 0, &available, 0) || available > 0;
  return !GetConsoleMode (handle, &mode);
}

/* select for reads: no descriptor in WRITEFDS or EXCEPTFDS is ever ready.
   Returns -1 with errno set where one in READFDS is not open, and once a
   signal has been caught. */
int
select (int nfds, fd_set *readfds, fd_set *writefds, fd_set *exceptfds, struct timeval *timeout)
{
  fd_set asked;
  ULONGLONG start, waited, limit;
  HANDLE caught;
  DWORD pause;
  int fd, count;

  for (fd = 0; readfds && fd < nfds; fd++)
    if (readfds->member[fd] && _get_osfhandle (fd) == -1)
      {
	errno = EBADF;
	return -1;
      }
  if (readfds)
    asked = *readfds;
  if (writefds)
    FD_ZERO (writefds);
  if (exceptfds)
    FD_ZERO (exceptfds);
  limit = timeout ? timeout->tv_sec * 1000ULL + (timeout->tv_usec + 999) / 1000 : ULLONG_MAX;
  start = GetTickCount64 ();
  caught = w32_next_signal ();
  for (;;)
    {
      count = 0;
      for (fd = 0; readfds && fd < nfds; fd++)
	{
	  readfds->member[fd] = asked.member[fd] && readable (fd);
	  count += readfds->member[fd];
	}
      waited = GetTickCount64 () - start;
      if (count > 0 || waited >= limit)
	return count;
      pause = limit - waited < SELECT_POLL_MS ? (DWORD) (limit - waited) : SELECT_POLL_MS;
      if (caught == 0)
	Sleep (pause);
      else if (WaitForSingleObject (caught, pause) == WAIT_OBJECT_0)
	{
	  errno = EINTR;
	  return -1;
	}
    }
}

/* Whether the first bytes of the regular file PATH say it is a program:
   a script with an interpreter line, or a PE image. */
static int
starts_as_program (const char *path)
{
  char magic[MAGIC_BYTES];
  int fd, n;

  fd = _open (path, O_RDONLY | O_BINARY | O_NOINHERIT);
  if (fd < 0)
    return 0;
  n = _read (fd, magic, MAGIC_BYTES);
  _close (fd);
  return n == MAGIC_BYTES
    && ((magic[0] == '#' && magic[1] == '!') || (magic[0] == 'M' && magic[1] == 'Z'));
}

/* The UCRT's answer, owned by the process's id, with the owner's bits
   copied to the group's and others', and a program's execute bits. */
static void
fix_stat (const char *path, struct stat *st)
{
  st->st_uid = W32_ID;
  st->st_gid = W32_ID;
  if (path && S_ISREG (st->st_mode) && (st->st_mode & S_IXUSR) == 0
      && starts_as_program (path))
    st->st_mode |= S_IXUSR;
  st->st_mode |= (st->st_mode & S_IRWXU) >> 3;
  st->st_mode |= (st->st_mode & S_IRWXU) >> 6;
}

int
w32_stat (const char *path, struct stat *st)
{
  const char *device;

  device = device_name (path);
  if (device)
    {
      memset (st, 0, sizeof (*st));
      st->st_mode = S_IFCHR | S_IRUSR | S_IWUSR;
      fix_stat (0, st);
      return 0;
    }
  if (stat (path, st) != 0)
    return -1;
  fix_stat (path, st);
  return 0;
}

int
w32_fstat (int fd, struct stat *st)
{
  if (fstat (fd, st) != 0)
    return -1;
  fix_stat (0, st);
  return 0;
}

int
w32_mkdir (const char *path, mode_t mode)
{
  (void) mode;
  return _mkdir (path);
}

/* F_OK, R_OK and W_OK as the UCRT answers them; X_OK as w32_stat does. */
int
w32_access (const char *path, int mode)
{
  struct stat st;
  const char *device;

  device = device_name (path);
  if (device)
    return 0;
  if (mode & X_OK)
    {
      if (w32_stat (path, &st) != 0)
	return -1;
      if ((st.st_mode & S_IXUSR) == 0)
	{
	  errno = EACCES;
	  return -1;
	}
      mode &= ~X_OK;
    }
  return _access (path, mode);
}

/* The working directory with forward slashes, as bash's paths are spelled.
   With no buffer, the answer is allocated by the malloc bash links, so bash
   may free it. */
char *
w32_getcwd (char *buf, size_t size)
{
  char here[MAX_PATH * 4];
  size_t len;
  char *p;

  if (_getcwd (here, sizeof (here)) == 0)
    return 0;
  for (p = here; *p; p++)
    if (*p == '\\')
      *p = '/';
  len = strlen (here) + 1;
  if (buf == 0)
    {
      buf = malloc (size > len ? size : len);
      if (buf == 0)
	{
	  errno = ENOMEM;
	  return 0;
	}
    }
  else if (size < len)
    {
      errno = ERANGE;
      return 0;
    }
  memcpy (buf, here, len);
  return buf;
}

/* An open directory: Windows' search of it, what the search has found, and
   whether readdir has yet to give that. */
struct w32_dir
{
  HANDLE search;
  WIN32_FIND_DATAW found;
  int pending;
  struct dirent entry;
};

DIR *
w32_opendir (const char *name)
{
  DIR *dir;
  wchar_t *pattern, *end;
  int units;

  units = MultiByteToWideChar (CP_ACP, 0, name, -1, 0, 0);
  dir = malloc (sizeof (*dir));
  pattern = malloc (units * sizeof (*pattern) + sizeof (L"/*"));
  if (dir == 0 || pattern == 0)
    {
      free (dir);
      free (pattern);
      errno = ENOMEM;
      return 0;
    }
  MultiByteToWideChar (CP_ACP, 0, name, -1, pattern, units);
  /* "//" would begin a server's name, and "C:/" is not the directory "C:". */
  end = pattern + wcslen (pattern);
  if (end > pattern && wcschr (L"/\\:", end[-1]) == 0)
    *end++ = L'/';
  wcscpy (end, L"*");
  dir->search = FindFirstFileW (pattern, &dir->found);
  dir->pending = 1;
  if (dir->search == INVALID_HANDLE_VALUE)
    {
      errno = w32_errno_from_error (GetLastError ());
      free (dir);
      dir = 0;
    }
  free (pattern);
  return dir;
}

struct dirent *
w32_readdir (DIR *dir)
{
  if (!dir->pending && !FindNextFileW (dir->search, &dir->found))
    return 0;
  dir->pending = 0;
  WideCharToMultiByte (CP_ACP, 0, dir->found.cFileName, -1,
		       dir->entry.d_name, sizeof (dir->entry.d_name), 0, 0);
  return &dir->entry;
}

int
w32_closedir (DIR *dir)
{
  FindClose (dir->search);
  free (dir);
  return 0;
}

int
tcgetattr (int fd, struct termios *t)
{
  (void) fd;
  (void) t;
  errno = ENOTTY;
  return -1;
}

int
tcsetattr (int fd, int when, const struct termios *t)
{
  (void) fd;
  (void) when;
  (void) t;
  errno = ENOTTY;
  return -1;
}

/* The UCRT's own way to a stream's buffer, whose fields a FILE does not
   show: where the buffer starts, where its next byte goes and how many it
   has room for.  MinGW-w64 has it in its import library and in no header. */
extern errno_t __cdecl _get_stream_buffer_pointers (FILE *, char ***, char ***, int **);

/* Whether the last byte STREAM's buffer holds ends a line. */
static int
holds_ended_line (FILE *stream)
{
  char **start, **next;

  return _get_stream_buffer_pointers (stream, &start, &next, 0) == 0
    && *next > *start && (*next)[-1] == '\n';
}

/* The end of each call of bash's that writes to STREAM (externs.h).  RESULT
   is the call's own.  A line that the shell cannot write to a pipe whose
   reader has gone raises SIGPIPE at once. */
int
w32_end_line (FILE *stream, int result)
{
  if ((stream == stdout || stream == stderr)
      && holds_ended_line (stream)
      && fflush (stream) != 0)
    w32_check_broken_pipe (fileno (stream));
  return result;
}

void
w32_init (void)
{
  setvbuf (stderr, 0, _IOFBF, STDERR_BUFFER_BYTES);
  _setmode (0, _isatty (0) ? O_TEXT : O_BINARY);
  _setmode (1, O_BINARY);
  _setmode (2, O_BINARY);
  _fmode = O_BINARY;
}
