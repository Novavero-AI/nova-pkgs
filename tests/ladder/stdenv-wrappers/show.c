/* Prints what it was started with, one line for each thing, in UTF-8: each
   argument but the first, and for its own arguments "name", "env VAR",
   "directory", "stdin" and "exit CODE" what they say.  "wait FILE" makes FILE
   and then does nothing for a minute.  */
#include <windows.h>
#include <fcntl.h>
#include <io.h>
#include <stdio.h>
#include <stdlib.h>
#include <wchar.h>

int _dowildcard = 0;

static void
line (const wchar_t *what, const wchar_t *text)
{
  wprintf (L"%ls[%ls]\n", what, text);
}

int
wmain (int argc, wchar_t **argv)
{
  static wchar_t text[40000];
  int i;

  if (argc == 3 && !wcscmp (argv[1], L"exit"))
    ExitProcess (wcstoul (argv[2], NULL, 0));
  if (argc == 3 && !wcscmp (argv[1], L"wait"))
    {
      fclose (_wfopen (argv[2], L"w"));
      Sleep (60000);
      return 0;
    }
  if (argc == 3 && !wcscmp (argv[1], L"length"))
    {
      printf ("%u\n", (unsigned) wcslen (argv[2]));
      return 0;
    }
  if (argc == 2 && !wcscmp (argv[1], L"stdin"))
    {
      int c;
      _setmode (0, _O_BINARY);
      _setmode (1, _O_BINARY);
      while ((c = getchar ()) != EOF)
        putchar (c);
      return 0;
    }

  _setmode (1, _O_U8TEXT);
  if (argc == 2 && !wcscmp (argv[1], L"name"))
    line (L"name ", argv[0]);
  else if (argc == 2 && !wcscmp (argv[1], L"directory"))
    {
      GetCurrentDirectoryW (40000, text);
      line (L"directory ", text);
    }
  else if (argc == 3 && !wcscmp (argv[1], L"env"))
    {
      SetLastError (0);
      GetEnvironmentVariableW (argv[2], text, 40000);
      if (GetLastError () == ERROR_ENVVAR_NOT_FOUND)
        wprintf (L"unset\n");
      else
        line (L"", text);
    }
  else
    for (i = 1; i < argc; i++)
      line (L"", argv[i]);
  return 0;
}
