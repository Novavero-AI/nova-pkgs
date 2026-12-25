/* probe: what a program bash starts receives.  `probe args STATUS ARG...'
   writes each ARG between brackets on a line of its own, as the C runtime
   parsed the command line bash built, and exits with STATUS; `probe cat'
   copies its standard input to its standard output.  Both streams carry
   bytes as they are: the C library opens them in text mode, which writes each
   newline as CR LF and reads CR LF as a newline, and the checks compare
   the bytes bash reads back.

   `probe image FILE' reads the headers of the PE file FILE and writes
   whether its relocations are stripped or kept, whether its base is
   dynamic, as address randomisation makes it, or fixed, and whether it
   has a base relocation table.

   `probe ended PID' succeeds if PID is that of a process that has ended.
   Windows finds one only while a handle to it is open, and gives its pid to
   no new process while one is.

   `probe type LINE' types LINE and Enter into its console.

   `probe interrupt FILE SHELL SCRIPT' runs SCRIPT with SHELL and, once FILE is
   there, sends Ctrl+Break every INTERRUPT_MS until the shell ends.  The shell
   is a group of processes of its own, so that no other process on the console
   is sent any. */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if defined (_WIN32)
#  include <fcntl.h>
#  include <io.h>
#  include <windows.h>
#endif

#if defined (_WIN32)
/* A PE32 image's headers and a PE32+ image's share the signature and the
   file header, and the optional header's Magic says which the rest is:
   the two place DllCharacteristics and the directories differently. */
typedef union
{
  IMAGE_NT_HEADERS32 pe32;
  IMAGE_NT_HEADERS64 pe64;
} nt_headers;

static int
image (const char *name)
{
  static nt_headers nt;
  IMAGE_DOS_HEADER dos;
  IMAGE_DATA_DIRECTORY *directory;
  FILE *stream;
  WORD flags;
  DWORD count;

  stream = fopen (name, "rb");
  if (!stream || fread (&dos, sizeof dos, 1, stream) != 1
      || dos.e_magic != IMAGE_DOS_SIGNATURE
      || fseek (stream, dos.e_lfanew, SEEK_SET) != 0
      || fread (&nt, 1, sizeof nt, stream)
	 < 4 + sizeof (IMAGE_FILE_HEADER) + sizeof (WORD)
      || nt.pe32.Signature != IMAGE_NT_SIGNATURE)
    {
      fprintf (stderr, "probe: %s has no PE headers to read\n", name);
      return 1;
    }
  fclose (stream);
  if (nt.pe32.OptionalHeader.Magic == IMAGE_NT_OPTIONAL_HDR32_MAGIC)
    {
      flags = nt.pe32.OptionalHeader.DllCharacteristics;
      count = nt.pe32.OptionalHeader.NumberOfRvaAndSizes;
      directory = nt.pe32.OptionalHeader.DataDirectory;
    }
  else if (nt.pe64.OptionalHeader.Magic == IMAGE_NT_OPTIONAL_HDR64_MAGIC)
    {
      flags = nt.pe64.OptionalHeader.DllCharacteristics;
      count = nt.pe64.OptionalHeader.NumberOfRvaAndSizes;
      directory = nt.pe64.OptionalHeader.DataDirectory;
    }
  else
    {
      fprintf (stderr, "probe: %s's optional header has the magic 0x%x, "
	       "which is neither PE32's nor PE32+'s\n",
	       name, (unsigned) nt.pe32.OptionalHeader.Magic);
      return 1;
    }
  printf ("relocations %s, base %s, relocation table %s\n",
	  nt.pe32.FileHeader.Characteristics & IMAGE_FILE_RELOCS_STRIPPED
	  ? "stripped" : "kept",
	  flags & IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE ? "dynamic" : "fixed",
	  count > IMAGE_DIRECTORY_ENTRY_BASERELOC
	  && directory[IMAGE_DIRECTORY_ENTRY_BASERELOC].Size
	  ? "present" : "absent");
  return 0;
}

static int
ended (const char *pid)
{
  HANDLE process;
  DWORD waited;

  process = OpenProcess (SYNCHRONIZE, FALSE, strtoul (pid, 0, 10));
  if (process == 0)
    return 1;
  waited = WaitForSingleObject (process, 0);
  CloseHandle (process);
  return waited != WAIT_OBJECT_0;
}

static int
type (const char *line)
{
  INPUT_RECORD key = { 0 };
  HANDLE console;
  DWORD written;
  BOOL typed;

  console = CreateFileA ("CONIN$", GENERIC_READ | GENERIC_WRITE,
			 FILE_SHARE_READ | FILE_SHARE_WRITE, 0, OPEN_EXISTING, 0, 0);
  key.EventType = KEY_EVENT;
  key.Event.KeyEvent.bKeyDown = TRUE;
  key.Event.KeyEvent.wRepeatCount = 1;
  do
    {
      key.Event.KeyEvent.wVirtualKeyCode = *line ? 0 : VK_RETURN;
      key.Event.KeyEvent.uChar.AsciiChar = *line ? *line : '\r';
      typed = WriteConsoleInputA (console, &key, 1, &written);
    }
  while (typed && *line++);
  if (!typed)
    fprintf (stderr, "probe: cannot type into a console: error %lu\n", GetLastError ());
  CloseHandle (console);
  return !typed;
}

#define INTERRUPT_MS 100

static int
interrupt (const char *file, const char *shell, const char *script)
{
  STARTUPINFOA startup = { sizeof (startup) };
  PROCESS_INFORMATION process;
  char command[2 * MAX_PATH];

  startup.dwFlags = STARTF_USESTDHANDLES;
  startup.hStdInput = GetStdHandle (STD_INPUT_HANDLE);
  startup.hStdOutput = GetStdHandle (STD_OUTPUT_HANDLE);
  startup.hStdError = GetStdHandle (STD_ERROR_HANDLE);
  snprintf (command, sizeof (command), "\"%s\" \"%s\"", shell, script);
  if (!CreateProcessA (0, command, 0, 0, TRUE, CREATE_NEW_PROCESS_GROUP, 0, 0, &startup, &process))
    {
      fprintf (stderr, "probe: cannot start %s: error %lu\n", command, GetLastError ());
      return 1;
    }
  while (WaitForSingleObject (process.hProcess, INTERRUPT_MS) == WAIT_TIMEOUT)
    if (GetFileAttributesA (file) != INVALID_FILE_ATTRIBUTES)
      GenerateConsoleCtrlEvent (CTRL_BREAK_EVENT, process.dwProcessId);
  CloseHandle (process.hThread);
  CloseHandle (process.hProcess);
  return 0;
}
#endif

int
main (int argc, char **argv)
{
  int c, i;

#if defined (_WIN32)
  _setmode (_fileno (stdin), _O_BINARY);
  _setmode (_fileno (stdout), _O_BINARY);
#endif
  if (argc >= 2 && strcmp (argv[1], "cat") == 0)
    {
      while ((c = getchar ()) != EOF)
	putchar (c);
      return 0;
    }
#if defined (_WIN32)
  if (argc == 3 && strcmp (argv[1], "image") == 0)
    return image (argv[2]);
  if (argc == 3 && strcmp (argv[1], "ended") == 0)
    return ended (argv[2]);
  if (argc == 3 && strcmp (argv[1], "type") == 0)
    return type (argv[2]);
  if (argc == 5 && strcmp (argv[1], "interrupt") == 0)
    return interrupt (argv[2], argv[3], argv[4]);
#endif
  if (argc < 3 || strcmp (argv[1], "args") != 0)
    {
      fprintf (stderr, "usage: probe args STATUS ARG... | probe cat"
	       " | probe image FILE | probe ended PID | probe type LINE"
	       " | probe interrupt FILE SHELL SCRIPT\n");
      return 2;
    }
  for (i = 3; i < argc; i++)
    printf ("[%s]\n", argv[i]);
  return atoi (argv[2]);
}
