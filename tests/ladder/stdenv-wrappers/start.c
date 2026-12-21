/* Starts a program as cmake and ninja do, with CreateProcess and no shell:
     start run PROGRAM FILE   with each line of FILE, UTF-8, as what follows
                              the program's name in its command line, as it is
     start kill PROGRAM FILE  with "wait FILE", ends the program it started
                              once FILE is there, and says whether FILE.pid's
                              process, if any, is left
   and prints the exit code of each.  */
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include <tlhelp32.h>
#include <wchar.h>

static wchar_t program[32768], command[65536], rest[32768];

static HANDLE
start (DWORD *id)
{
  STARTUPINFOW startup = { .cb = sizeof startup };
  PROCESS_INFORMATION process;

  swprintf (command, 65536, L"\"%ls\"%ls", program, rest);
  if (!CreateProcessW (program, command, NULL, NULL, TRUE, 0, NULL, NULL,
                       &startup, &process))
    {
      printf ("CreateProcess: error %lu\n", GetLastError ());
      exit (1);
    }
  CloseHandle (process.hThread);
  if (id)
    *id = process.dwProcessId;
  return process.hProcess;
}

static DWORD
finish (HANDLE process)
{
  DWORD code;

  WaitForSingleObject (process, INFINITE);
  GetExitCodeProcess (process, &code);
  CloseHandle (process);
  return code;
}

int
main (int argc, char **argv)
{
  if (argc != 4)
    return 2;
  MultiByteToWideChar (CP_UTF8, 0, argv[2], -1, program, 32768);

  if (!strcmp (argv[1], "run"))
    {
      static char bytes[100000];
      FILE *lines = fopen (argv[3], "rb");

      while (fgets (bytes, sizeof bytes, lines))
        {
          bytes[strcspn (bytes, "\n")] = 0;
          MultiByteToWideChar (CP_UTF8, 0, bytes, -1, rest, 32768);
          printf ("exit code %lu\n", finish (start (NULL)));
          fflush (stdout);
        }
      return 0;
    }
  else
    {
      DWORD id;
      HANDLE wrapper, snapshot, child = NULL;
      PROCESSENTRY32 entry = { .dwSize = sizeof entry };
      int tries;

      swprintf (rest, 32768, L" wait %hs", argv[3]);
      wrapper = start (&id);
      for (tries = 0; GetFileAttributesA (argv[3]) == INVALID_FILE_ATTRIBUTES; tries++)
        {
          if (tries == 200)
            {
              puts ("the program never ran");
              return 1;
            }
          Sleep (50);
        }
      snapshot = CreateToolhelp32Snapshot (TH32CS_SNAPPROCESS, 0);
      for (BOOL more = Process32First (snapshot, &entry); more;
           more = Process32Next (snapshot, &entry))
        if (entry.th32ParentProcessID == id
            && !strcmp (entry.szExeFile, "show.exe"))
          child = OpenProcess (SYNCHRONIZE, FALSE, entry.th32ProcessID);
      if (!child)
        {
          puts ("the wrapper has no child");
          return 1;
        }
      TerminateProcess (wrapper, 9);
      finish (wrapper);
      puts (WaitForSingleObject (child, 10000) == WAIT_OBJECT_0
            ? "the program ended with its wrapper" : "the program is left");
      return 0;
    }
}
