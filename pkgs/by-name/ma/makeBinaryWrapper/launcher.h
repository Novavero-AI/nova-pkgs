/* What every wrapper makeBinaryWrapper makes does when it runs, given what
   make-binary-wrapper.sh writes from the wrapper's arguments: it changes the
   environment, starts the program with the wrapper's flags around its own
   arguments, waits for it and exits with its exit code.

   Unix's execv puts the program in place of the wrapper.  Windows has no
   such call, and the C library's of that name starts the program and exits at
   once, so the caller would go on before the program has finished.

   The arguments the wrapper was started with are not taken apart.  Windows
   gives a program its command line as one string, which each program splits
   by its own rules, so what follows the program's name in it is handed on
   as it is, and only the wrapper's own flags are quoted here.  */
#define WIN32_LEAN_AND_MEAN
#define _WIN32_WINNT 0x0601
#include <windows.h>

/* The runtime's main expands no wildcard: it reads the command line too, and
   what it makes of it is not used.  */
int _dowildcard = 0;

/* The longest command line CreateProcess takes, with its final null, and
   the longest value of an environment variable.  */
#define LONGEST 32767

struct change {
  enum { SET, SET_DEFAULT, UNSET, PREFIX, SUFFIX } what;
  const wchar_t *name;
  const wchar_t *value;
  const wchar_t *separator;
};

struct wrapper {
  const wchar_t *program;
  const wchar_t *argv0;            /* null: the name the wrapper was given */
  const wchar_t *directory;        /* null: the current one */
  const wchar_t *const *before;    /* flags, to a null */
  const wchar_t *const *after;
  const struct change *changes;    /* to one with a null name */
};

struct text {
  wchar_t at[LONGEST];
  size_t length;
};

static struct text command;
static struct text variable;
static const struct wrapper *running;

/* Says why the program did not run, and exits as a shell does for a command
   it cannot start.  */
static void __attribute__ ((noreturn))
fail (const wchar_t *why, DWORD error)
{
  static wchar_t message[2048];
  static char bytes[8192];
  DWORD written;
  int length;

  if (error)
    wsprintfW (message, L"wrapper of %.900s: %s: Windows error %lu\n",
               running->program, why, error);
  else
    wsprintfW (message, L"wrapper of %.900s: %s\n", running->program, why);
  length = WideCharToMultiByte (CP_UTF8, 0, message, -1, bytes, sizeof bytes,
                                NULL, NULL);
  if (length > 1)
    WriteFile (GetStdHandle (STD_ERROR_HANDLE), bytes, length - 1, &written,
               NULL);
  ExitProcess (127);
}

static void
add_char (struct text *text, wchar_t c)
{
  if (text->length + 1 >= LONGEST)
    fail (text == &command
          ? L"the command line is longer than the 32766 characters Windows takes"
          : L"an environment variable is longer than Windows takes", 0);
  text->at[text->length++] = c;
  text->at[text->length] = 0;
}

static void
add (struct text *text, const wchar_t *more)
{
  while (*more)
    add_char (text, *more++);
}

/* Adds an argument so that the C runtime's rules read it back as it is: in
   quotes if it is empty or holds a space, a tab, a newline or a quote, with
   a backslash before each quote and before each backslash of a run that a
   quote follows.  */
static void
add_argument (const wchar_t *argument)
{
  size_t backslashes = 0;

  if (*argument && !wcspbrk (argument, L" \t\n\v\""))
    {
      add (&command, argument);
      return;
    }
  add_char (&command, L'"');
  for (;; argument++)
    {
      if (*argument == L'\\')
        {
          backslashes++;
          continue;
        }
      if (!*argument || *argument == L'"')
        backslashes *= 2;
      for (; backslashes; backslashes--)
        add_char (&command, L'\\');
      if (!*argument)
        break;
      if (*argument == L'"')
        add_char (&command, L'\\');
      add_char (&command, *argument);
    }
  add_char (&command, L'"');
}

/* Where the arguments begin in the command line, after the program's name,
   which ends at the first space or tab outside quotes.  */
static const wchar_t *
end_of_name (const wchar_t *line)
{
  BOOL quoted = FALSE;

  for (; *line && (quoted || (*line != L' ' && *line != L'\t')); line++)
    if (*line == L'"')
      quoted = !quoted;
  return line;
}

static void
change_environment (const struct change *change)
{
  static wchar_t old[LONGEST];
  const wchar_t *value = change->value;
  DWORD length;

  SetLastError (ERROR_SUCCESS);
  length = GetEnvironmentVariableW (change->name, old, LONGEST);
  if (length >= LONGEST)
    fail (L"an environment variable is longer than Windows takes", 0);

  switch (change->what)
    {
    case SET:
      break;
    case SET_DEFAULT:
      if (length || GetLastError () != ERROR_ENVVAR_NOT_FOUND)
        return;
      break;
    case UNSET:
      SetEnvironmentVariableW (change->name, NULL);
      return;
    case PREFIX:
    case SUFFIX:
      if (!length)
        break;
      variable.length = 0;
      add (&variable, change->what == PREFIX ? value : old);
      add (&variable, change->separator);
      add (&variable, change->what == PREFIX ? old : value);
      value = variable.at;
      break;
    }
  if (!SetEnvironmentVariableW (change->name, value))
    fail (L"cannot set an environment variable", GetLastError ());
}

/* Ctrl-C and Ctrl-Break reach the program as well, which says what they
   do; the wrapper goes on waiting for it.  */
static BOOL WINAPI
leave_to_program (DWORD event)
{
  return event == CTRL_C_EVENT || event == CTRL_BREAK_EVENT;
}

static int
launch (const struct wrapper *wrapper)
{
  const wchar_t *line = GetCommandLineW ();
  const wchar_t *arguments = end_of_name (line);
  const struct change *change;
  const wchar_t *const *flag;
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = { 0 };
  STARTUPINFOW startup;
  PROCESS_INFORMATION program;
  HANDLE job;
  DWORD code;

  running = wrapper;

  if (wrapper->argv0)
    add_argument (wrapper->argv0);
  else
    for (; line < arguments; line++)
      add_char (&command, *line);
  for (flag = wrapper->before; *flag; flag++)
    {
      add_char (&command, L' ');
      add_argument (*flag);
    }
  add (&command, arguments);
  for (flag = wrapper->after; *flag; flag++)
    {
      add_char (&command, L' ');
      add_argument (*flag);
    }

  for (change = wrapper->changes; change->name; change++)
    change_environment (change);

  /* The program dies with the wrapper, so a caller that kills what it
     started has killed the program.  What the program starts is its own.  */
  job = CreateJobObjectW (NULL, NULL);
  limits.BasicLimitInformation.LimitFlags =
    JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE | JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK;
  if (job)
    SetInformationJobObject (job, JobObjectExtendedLimitInformation, &limits,
                             sizeof limits);

  SetConsoleCtrlHandler (leave_to_program, TRUE);

  /* The program gets what the wrapper was started with: its window, its
     standard handles and the files its C runtime was handed.  */
  GetStartupInfoW (&startup);
  startup.lpReserved = NULL;
  if (!CreateProcessW (wrapper->program, command.at, NULL, NULL, TRUE,
                       CREATE_SUSPENDED, NULL, wrapper->directory, &startup,
                       &program))
    fail (L"cannot start it", GetLastError ());
  if (job)
    AssignProcessToJobObject (job, program.hProcess);
  ResumeThread (program.hThread);
  CloseHandle (program.hThread);

  if (WaitForSingleObject (program.hProcess, INFINITE) != WAIT_OBJECT_0
      || !GetExitCodeProcess (program.hProcess, &code))
    fail (L"cannot wait for it", GetLastError ());
  ExitProcess (code);
}
