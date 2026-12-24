/* names files DIRECTORY prints the directory's file names, and names words
   WORD... its words, as Windows holds them: the hexadecimal UTF-16 units of
   each, one name or word a line.  It reads them through Windows' wide
   interfaces, so no code page is involved.  names long paths prints 1 where
   the machine's LongPathsEnabled setting is on, which lets a program that
   asks for it open a long path, and 0 where it is off or not set. */
#include <fcntl.h>
#include <io.h>
#include <stdio.h>
#include <windows.h>
#include <shellapi.h>

static void
print_units (const wchar_t *text)
{
  for (; *text; text++)
    printf ("%04x%s", *text, text[1] ? " " : "");
  printf ("\n");
}

int
main (void)
{
  int count, i;
  wchar_t **words = CommandLineToArgvW (GetCommandLineW (), &count);

  if (!words || count < 3)
    return 2;
  /* Lines end in LF, as the ones check.sh expects do. */
  _setmode (_fileno (stdout), _O_BINARY);
  if (words[1][0] == L'w')
    {
      for (i = 2; i < count; i++)
        print_units (words[i]);
      return 0;
    }
  if (words[1][0] == L'l')
    {
      DWORD enabled = 0, size = sizeof enabled;

      RegGetValueW (HKEY_LOCAL_MACHINE, L"SYSTEM\\CurrentControlSet\\Control\\FileSystem", L"LongPathsEnabled", RRF_RT_REG_DWORD, NULL, &enabled, &size);
      printf ("%d\n", enabled == 1);
      return 0;
    }

  WIN32_FIND_DATAW found;
  wchar_t pattern[MAX_PATH];
  HANDLE search;

  if (lstrlenW (words[2]) + 3 > MAX_PATH)
    return 2;
  lstrcpyW (pattern, words[2]);
  lstrcatW (pattern, L"/*");
  search = FindFirstFileW (pattern, &found);
  if (search == INVALID_HANDLE_VALUE)
    return 1;
  do
    if (found.cFileName[0] != L'.')
      print_units (found.cFileName);
  while (FindNextFileW (search, &found));
  FindClose (search);
  return 0;
}
