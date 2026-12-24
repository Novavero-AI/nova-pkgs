/* cmd-sh: the part of cmd.exe's language that Perl's makefiles for Windows are
 * written in, so that building Perl starts no cmd.exe, a program from outside
 * the store.
 *
 *   cmd-sh /c COMMAND       as make starts its shell: one argument.  -c, which
 *                           make gives a shell unless told another, is the same
 *   cmd-sh /x/d/c COMMAND   as perl starts PERL5SHELL: the rest of the line
 *   cmd-sh /p COMMAND       as cmd-sh starts itself for each side of a |
 *
 * It knows & && || | ( ) > >> < 2> 2>&1, ^ and quotes, %NAME%, if [not] exist, and
 * the commands in the table below, with the switches each names.  A line is read
 * as cmd.exe reads one it is given, which is not how it reads a batch file's: %%
 * and the name of a variable that is not set stay as they are.
 *
 * Anything else of cmd.exe's is an error that names it, so that a command does what
 * it does there or fails.  An error of syntax stops a line before any of it runs, and
 * what a command or a | does not support stops it when its turn comes.  Where cmd.exe
 * would fail this may do what was meant: a program's path and one in quotes may have
 * / for \, and copy takes a hidden file.
 *
 * make takes a shell with "cmd" for its name for cmd.exe and gives it a batch
 * file, which Windows starts through cmd.exe itself, so this has another name.
 */
#include <windows.h>
#include <ctype.h>
#include <fcntl.h>
#include <io.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#define BLANKS " \t"
#define SEPARATORS ",;=" /* which cmd.exe ends a word at too, outside quotes */

/* ---- Errors. */

static void complain(const char *format, va_list args) {
  fflush(stdout);
  fprintf(stderr, "cmd-sh: ");
  vfprintf(stderr, format, args);
  fprintf(stderr, "\n");
  fflush(stderr);
}

/* Ends the line. */
static void die(const char *format, ...) {
  va_list args;
  va_start(args, format);
  complain(format, args);
  va_end(args);
  exit(1);
}

/* Fails the command, and not what comes after it. */
static int failed(const char *format, ...) {
  va_list args;
  va_start(args, format);
  complain(format, args);
  va_end(args);
  return 1;
}

static void flush_output(void) {
  if (fflush(stdout) || ferror(stdout)) die("cannot write the output");
}

/* ---- Text. */

static char *copy_of(const char *s, size_t n) {
  char *t = malloc(n + 1);
  if (!t) die("out of memory");
  memcpy(t, s, n);
  t[n] = 0;
  return t;
}

/* The text in the code page, which the rest of this is written for.  Windows would
 * put a ? for a character that is not in it, or one that looks like it, and the
 * name of a file would then be a pattern or the name of another. */
static char *narrow(const wchar_t *text) {
  int utf8 = GetACP() == CP_UTF8; /* which takes neither the flag nor &lost */
  DWORD flags = utf8 ? 0 : WC_NO_BEST_FIT_CHARS;
  int size = WideCharToMultiByte(CP_ACP, flags, text, -1, NULL, 0, NULL, NULL);
  char *narrowed = malloc(size ? size : 1);
  BOOL lost = FALSE;
  if (!narrowed) die("out of memory");
  if (!WideCharToMultiByte(CP_ACP, flags, text, -1, narrowed, size, NULL, utf8 ? NULL : &lost))
    die("cannot read a name: error %lu", GetLastError());
  if (lost) die("a character is outside the code page: %s", narrowed);
  return narrowed;
}

static int is_blank(char c) { return c == ' ' || c == '\t'; }

/* Takes the word at the cursor, which one of ends ends outside quotes, without its
 * quotes and with what follows an escape as it is. */
static char *take_word(char **cursor, const char *ends, char escape) {
  char *s = *cursor, *word = copy_of(s, strlen(s)), *out = word;
  int quoted = 0;
  for (; *s && (quoted || !strchr(ends, *s)); s++) {
    if (*s == '"') quoted = !quoted;
    else {
      if (*s == escape && !quoted && s[1]) s++;
      *out++ = *s;
    }
  }
  *out = 0;
  *cursor = s;
  return word;
}

struct words {
  char *word[16];
  int n;
  char switches[16]; /* the letters of those given */
};

/* Takes a command's arguments apart: its words, each a path, and its switches,
 * each one of those it knows.  A / begins a switch in the middle of a word too. */
static void split(struct words *w, const char *command, const char *known, char *s) {
  memset(w, 0, sizeof *w);
  for (;;) {
    s += strspn(s, BLANKS);
    if (!*s) return;
    if (strchr(SEPARATORS, *s)) die("%s: a %c outside quotes is not supported", command, *s);
    if (*s == '/') {
      char letter = (char)tolower((unsigned char)s[1]);
      if (!letter || !strchr(known, letter) || (s[2] && !strchr(BLANKS "/", s[2])))
        die("%s %.*s is not supported", command, (int)strcspn(s, BLANKS), s);
      if (!strchr(w->switches, letter)) w->switches[strlen(w->switches)] = letter;
      s += 2;
    } else {
      char *word = take_word(&s, BLANKS SEPARATORS "/", 0);
      if (w->n == sizeof w->word / sizeof *w->word) die("%s: too many words", command);
      for (char *p = word; *p; p++)
        if (*p == '/') *p = '\\';
      w->word[w->n++] = word;
    }
  }
}

static int has(const struct words *w, char letter) { return strchr(w->switches, letter) != NULL; }

/* ---- Files. */

static int is_dir(const char *path) {
  DWORD a = GetFileAttributesA(path);
  return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
}

/* Whether a path or a pattern names something. */
static int exists(const char *path) {
  WIN32_FIND_DATAA found;
  HANDLE h;
  if (!strpbrk(path, "*?")) return GetFileAttributesA(path) != INVALID_FILE_ATTRIBUTES;
  h = FindFirstFileA(path, &found);
  if (h == INVALID_HANDLE_VALUE) return 0;
  FindClose(h);
  return 1;
}

/* The length of a path's directory, with its last separator. */
static size_t dir_length(const char *path) {
  size_t n = strlen(path);
  while (n && !strchr("\\:", path[n - 1])) n--;
  return n;
}

/* Puts the path of a name in a directory of n characters into to, of MAX_PATH. */
static void join(char *to, const char *dir, size_t n, const char *name) {
  if (n + strlen(name) + 2 > MAX_PATH) die("path too long: %.*s\\%s", (int)n, dir, name);
  memcpy(to, dir, n);
  if (n && !strchr("\\:", to[n - 1])) to[n++] = '\\';
  strcpy(to + n, name);
}

/* Makes a directory and those above it. */
static int make_dirs(const char *path) {
  char part[MAX_PATH], above[MAX_PATH];
  size_t n = strlen(path);
  while (n && path[n - 1] == '\\') n--;
  join(part, "", 0, path);
  part[n] = 0;
  if (!n || is_dir(part)) return 0;
  n = dir_length(part);
  join(above, "", 0, part);
  above[n] = 0;
  if (n > 1 && above[n - 1] == '\\' && make_dirs(above)) return 1;
  if (CreateDirectoryA(part, NULL)) return 0;
  return failed("cannot make the directory %s: error %lu", part, GetLastError());
}

/* Copies a file over what is there, unless that is read-only. */
static int copy_file(const char *from, const char *to) {
  if (!CopyFileA(from, to, FALSE))
    return failed("cannot copy %s to %s: error %lu", from, to, GetLastError());
  SetFileAttributesA(to, FILE_ATTRIBUTE_NORMAL); /* a copy of a read-only file is writable */
  return 0;
}

/* Whether a file was written later than another, or that one is not there. */
static int is_newer(const char *file, const char *other) {
  WIN32_FILE_ATTRIBUTE_DATA a, b;
  return !GetFileAttributesExA(other, GetFileExInfoStandard, &b) ||
         !GetFileAttributesExA(file, GetFileExInfoStandard, &a) ||
         CompareFileTime(&a.ftLastWriteTime, &b.ftLastWriteTime) > 0;
}

/* Copies the files a pattern names into a directory as xcopy does, and adds how
 * many it named to count.  It passes over hidden ones, and goes through links to
 * directories. */
static int copy_tree(const char *pattern, const char *dir, const struct words *w, int *count) {
  wchar_t wide[MAX_PATH];
  WIN32_FIND_DATAW found;
  HANDLE search;
  int bad = 0;
  if (!MultiByteToWideChar(CP_ACP, 0, pattern, -1, wide, MAX_PATH))
    die("path too long: %s", pattern);
  search = FindFirstFileW(wide, &found);
  if (search == INVALID_HANDLE_VALUE) return 0;
  do {
    char from[MAX_PATH], to[MAX_PATH], all[MAX_PATH], *name;
    if (!wcscmp(found.cFileName, L".") || !wcscmp(found.cFileName, L"..")) continue;
    if (found.dwFileAttributes & (FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM)) continue;
    name = narrow(found.cFileName);
    join(from, pattern, dir_length(pattern), name);
    join(to, dir, strlen(dir), name);
    free(name);
    if (found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
      if (!has(w, 'e')) continue;
      join(all, from, strlen(from), "*");
      bad |= make_dirs(to) | copy_tree(all, to, w, count);
    } else {
      ++*count;
      if (has(w, 'd') && !is_newer(from, to)) continue;
      if (has(w, 'r')) SetFileAttributesA(to, FILE_ATTRIBUTE_NORMAL);
      bad |= make_dirs(dir) || copy_file(from, to);
    }
  } while (FindNextFileW(search, &found));
  if (GetLastError() != ERROR_NO_MORE_FILES) die("cannot read the directory of %s", pattern);
  FindClose(search);
  return bad;
}

/* ---- The commands.  Each takes what is written after its name. */

static int do_echo(char *args) {
  const char *text = args + strspn(args, BLANKS);
  size_t n = strcspn(text, BLANKS);
  int alone = !text[n + strspn(text + n, BLANKS)];
  int own = !n || (n == 2 && !_strnicmp(text, "on", n)) || (n == 3 && !_strnicmp(text, "off", n));
  if (*args != '.' && alone && own)
    die("echo%s is about cmd.exe's own echo and is not supported", args);
  printf("%s\n", args + 1);
  return 0;
}

/* rem., which takes a redirection.  All that comes after rem and a blank is text. */
static int do_rem(char *args) {
  (void)args;
  return 0;
}

static int do_exit(char *args) {
  struct words w;
  split(&w, "exit", "", args);
  if (w.n != 1 || w.word[0][strspn(w.word[0], "0123456789")]) die("exit takes a number");
  flush_output();
  exit(atoi(w.word[0]));
}

static int do_cd(char *args) {
  char here[MAX_PATH];
  struct words w;
  split(&w, "cd", "", args);
  if (w.n > 1) die("cd takes one directory");
  if (!GetCurrentDirectoryA(sizeof here, here)) die("the working directory's path is too long");
  if (!w.n) {
    printf("%s\n", here);
    return 0;
  }
  if (w.word[0][0] && w.word[0][1] == ':' && _strnicmp(w.word[0], here, 1))
    die("cd to another drive is not supported");
  return SetCurrentDirectoryA(w.word[0]) ? 0 : failed("cannot enter %s", w.word[0]);
}

static int do_mkdir(char *args) {
  int bad = 0;
  struct words w;
  split(&w, "mkdir", "", args);
  if (!w.n) die("mkdir takes a directory");
  for (int i = 0; i < w.n; i++)
    bad |= exists(w.word[i]) ? failed("%s is there already", w.word[i]) : make_dirs(w.word[i]);
  return bad;
}

static int do_copy(char *args) {
  char to[MAX_PATH];
  struct words w;
  split(&w, "copy", "", args);
  if (w.n != 2 || strpbrk(w.word[0], "*?+")) die("copy takes one file and where to copy it");
  if (is_dir(w.word[1])) join(to, w.word[1], strlen(w.word[1]), w.word[0] + dir_length(w.word[0]));
  else join(to, "", 0, w.word[1]);
  return copy_file(w.word[0], to);
}

/* Whether a directory is the one that a path or a pattern is in, or below it. */
static int is_within(const char *dir, const char *path) {
  char here[MAX_PATH], inner[MAX_PATH], outer[MAX_PATH];
  DWORD n, m = GetFullPathNameA(dir, sizeof inner, inner, NULL);
  join(here, path, dir_length(path), ".");
  n = GetFullPathNameA(here, sizeof outer, outer, NULL);
  if (!n || n >= sizeof outer || !m || m >= sizeof inner) die("path too long: %s", dir);
  return !_strnicmp(inner, outer, n) && (outer[n - 1] == '\\' || !inner[n] || inner[n] == '\\');
}

/* Its target is a directory, spelled dir\ or dir\*.* where it may not be there. */
static int do_xcopy(char *args) {
  char from[MAX_PATH], to[MAX_PATH];
  int count = 0, bad;
  size_t n;
  struct words w;
  split(&w, "xcopy", "defiry", args);
  if (w.n != 2 || !has(&w, 'y')) die("xcopy takes /y, what to copy and a directory");
  if (is_dir(w.word[0])) join(from, w.word[0], strlen(w.word[0]), "*");
  else {
    /* xcopy looks for the pattern in the directories below too. */
    const char *pattern = w.word[0] + dir_length(w.word[0]);
    if (has(&w, 'e') && strcmp(pattern, "*") && strcmp(pattern, "*.*"))
      die("xcopy /e takes a directory and not %s", w.word[0]);
    join(from, "", 0, w.word[0]);
  }
  join(to, "", 0, w.word[1]);
  n = strlen(to);
  if (n > 3 && !strcmp(to + n - 4, "\\*.*")) to[n -= 3] = 0;
  if (!is_dir(to) && (!n || to[n - 1] != '\\'))
    die("xcopy: %s is no directory, and one to make ends with a backslash", to);
  if (has(&w, 'e') && is_within(to, from)) die("xcopy /e: %s is in what it would copy", to);
  bad = copy_tree(from, to, &w, &count);
  return count ? bad : failed("xcopy: there is no file %s", w.word[0]);
}

/* Prints a file's bytes as they are. */
static int do_type(char *args) {
  char buffer[65536];
  size_t n;
  int mode, unread;
  FILE *f;
  struct words w;
  split(&w, "type", "", args);
  if (w.n != 1 || strpbrk(w.word[0], "*?")) die("type takes one file");
  if (!(f = fopen(w.word[0], "rb"))) return failed("type: cannot open %s", w.word[0]);
  flush_output();
  mode = _setmode(1, _O_BINARY);
  while ((n = fread(buffer, 1, sizeof buffer, f)) > 0) fwrite(buffer, 1, n, stdout);
  unread = ferror(f);
  fclose(f);
  flush_output();
  _setmode(1, mode);
  return unread ? failed("type: cannot read %s", w.word[0]) : 0;
}

static int do_set(char *args) {
  char *equals;
  args += strspn(args, BLANKS);
  equals = strchr(args, '=');
  if (!equals || equals == args || strchr("/\"", *args))
    die("set %s is not supported: it takes NAME=VALUE", args);
  *equals = 0;
  SetEnvironmentVariableA(args, equals[1] ? equals + 1 : NULL);
  return 0;
}

/* The commands that cmd-sh knows.  xcopy is a program of Windows' own. */
static const struct {
  const char *name;
  const char *next; /* what may follow the name with no blank, beside a / */
  int (*run)(char *);
} commands[] = {
  {"cd", ".\\", do_cd},    {"copy", "", do_copy},   {"echo", ".", do_echo},
  {"exit", "", do_exit},   {"mkdir", "", do_mkdir}, {"rem", ".", do_rem},
  {"set", "", do_set},     {"type", "", do_type},   {"xcopy", "", do_xcopy},
};

/* cmd.exe's other commands, named so that no program on PATH is taken for one. */
static const char *const unsupported[] = {
  "assoc", "break", "call",   "chdir", "cls",    "color", "date",     "del",   "dir",
  "dpath", "endlocal", "erase", "for", "ftype",  "goto",  "if",       "md",    "mklink",
  "move",  "path",  "pause",  "popd",  "prompt", "pushd", "rd",       "ren",   "rename",
  "rmdir", "setlocal", "shift", "start", "time", "title", "ver",      "verify", "vol",
};

/* ---- Programs. */

/* Finds a program by its path, or by its name in the working directory or on
 * PATH, as cmd.exe does; the name may leave out .exe.  SearchPath's own order has
 * Windows' directories before PATH, where a sort or a find that is not the
 * build's would be found. */
static int find(const char *name, char *path) {
  static char dirs[32768 + 2] = ".;";
  char with_exe[MAX_PATH];
  const char *names[] = {name, with_exe};
  DWORD n = GetEnvironmentVariableA("PATH", dirs + 2, sizeof dirs - 2);
  if (n >= sizeof dirs - 2) die("PATH is too long");
  dirs[2 + n] = 0;
  if (!*name || strlen(name) + 5 > MAX_PATH) return 0;
  strcat(strcpy(with_exe, name), ".exe");
  for (int i = strchr(name + dir_length(name), '.') ? 0 : 1; i < 2; i++) {
    if (dir_length(name)) strcpy(path, names[i]);
    else {
      n = SearchPathA(dirs, names[i], NULL, MAX_PATH, path, NULL);
      if (!n || n >= MAX_PATH) continue;
    }
    if (exists(path) && !is_dir(path)) return 1;
  }
  return 0;
}

/* Starts a program with its line as it is written. */
static HANDLE start(const char *path, char *line, HANDLE in, HANDLE out) {
  STARTUPINFOA start = {.cb = sizeof start, .dwFlags = STARTF_USESTDHANDLES};
  PROCESS_INFORMATION process;
  start.hStdInput = in;
  start.hStdOutput = out;
  start.hStdError = (HANDLE)_get_osfhandle(2);
  if (!CreateProcessA(path, line, NULL, NULL, TRUE, 0, NULL, NULL, &start, &process))
    die("cannot start %s: error %lu", path, GetLastError());
  CloseHandle(process.hThread);
  return process.hProcess;
}

static int wait_for(HANDLE process) {
  DWORD code;
  WaitForSingleObject(process, INFINITE);
  if (!GetExitCodeProcess(process, &code))
    die("a program's status is lost: error %lu", GetLastError());
  CloseHandle(process);
  return (int)code;
}

static int run_program(char *line) {
  char path[MAX_PATH], *end = line, *name = take_word(&end, BLANKS, 0);
  size_t n;
  for (char *p = name; *p; p++)
    if (*p == '/') *p = '\\';
  if (!find(name, path)) return failed("there is no program %s", name);
  n = strlen(path);
  if (n > 4 && (!_stricmp(path + n - 4, ".bat") || !_stricmp(path + n - 4, ".cmd")))
    die("%s is a batch file, which only cmd.exe runs", path);
  free(name);
  return wait_for(start(path, line, (HANDLE)_get_osfhandle(0), (HANDLE)_get_osfhandle(1)));
}

/* Whether a text begins with the name of a command. */
static int names(const char *text, const char *name, const char *next) {
  size_t n = strlen(name);
  return !_strnicmp(text, name, n) &&
         (!text[n] || strchr(BLANKS SEPARATORS "/", text[n]) || strchr(next, text[n]));
}

/* Runs a command's text: one of the table's commands or a program. */
static int run_text(char *text) {
  text += strspn(text, BLANKS);
  for (size_t i = 0; i < sizeof commands / sizeof *commands; i++)
    if (names(text, commands[i].name, commands[i].next))
      return commands[i].run(text + strlen(commands[i].name));
  for (size_t i = 0; i < sizeof unsupported / sizeof *unsupported; i++)
    if (names(text, unsupported[i], "")) die("cmd.exe's %s is not supported", unsupported[i]);
  return run_program(text);
}

/* ---- The language. */

static char *at;   /* what is left of the line */
static int groups; /* how many groups the cursor is in: outside one a ) is text */

static void blanks(void) { at += strspn(at, BLANKS); }

/* Takes a word of the language, which a blank ends, if it is at the cursor. */
static int keyword(const char *name) {
  size_t n = strlen(name);
  if (_strnicmp(at, name, n) || !is_blank(at[n])) return 0;
  at += n;
  blanks();
  return 1;
}

/* Takes the name of a file in the language, for a redirection or an if.  It may have
 * a ( and, outside a group, a ). */
static char *file_name(void) {
  char *name;
  blanks();
  name = take_word(&at, groups ? BLANKS SEPARATORS "&|<>)" : BLANKS SEPARATORS "&|<>", '^');
  if (!*name) die("a file name is missing");
  return name;
}

struct redirect {
  int fd, saved, same;
  char *file;
  char mode; /* r, w or a */
};

/* Opens the file of a redirection.  One that appends is opened for nothing but
 * appending (FILE_APPEND_DATA without FILE_WRITE_DATA), so that Windows puts each
 * write at the file's end, whoever makes it.  The C library's own append moves
 * to the end only for what cmd-sh writes, and a program would write over the
 * file from its start.  A move to the end here would not do either, where
 * another command appends to the file while this one has it open. */
static int open_file(const char *file, char mode) {
  if (mode == 'a') {
    HANDLE h = CreateFileA(file, FILE_GENERIC_WRITE & ~FILE_WRITE_DATA,
                           FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_ALWAYS,
                           FILE_ATTRIBUTE_NORMAL, NULL);
    return h == INVALID_HANDLE_VALUE ? -1 : _open_osfhandle((intptr_t)h, _O_APPEND | _O_TEXT);
  }
  return _open(file, _O_TEXT | (mode == 'r' ? _O_RDONLY : _O_WRONLY | _O_CREAT | _O_TRUNC),
               _S_IREAD | _S_IWRITE);
}

static void close_redirects(struct redirect *r, int n) {
  flush_output();
  while (n--) {
    _dup2(r[n].saved, r[n].fd);
    _close(r[n].saved);
  }
}

/* Makes a command's redirections, or none and fails it. */
static int open_redirects(struct redirect *r, int n) {
  flush_output();
  for (int i = 0; i < n; i++) {
    int fd = r[i].file ? open_file(r[i].file, r[i].mode) : r[i].same;
    if (fd < 0) {
      close_redirects(r, i);
      return failed("cannot open %s", r[i].file);
    }
    r[i].saved = _dup(r[i].fd);
    if (r[i].saved < 0 || _dup2(fd, r[i].fd)) die("cannot redirect %d", r[i].fd);
    if (r[i].file) _close(fd);
  }
  return 0;
}

/* Takes a redirection at the cursor, if one is there. */
static int redirection(struct redirect *r, int *n) {
  char *s = at;
  int fd = -1;
  if (isdigit((unsigned char)*s) && (s[1] == '>' || s[1] == '<')) fd = *s++ - '0';
  if (*s != '>' && *s != '<') return 0;
  if (fd < 0) fd = *s == '>';
  if (fd > 2) die("a redirection of %d is not supported", fd);
  for (int i = 0; i < *n; i++)
    if (r[i].fd == fd) die("two redirections of %d are not supported", fd);
  r += (*n)++;
  r->fd = fd;
  r->file = NULL;
  r->mode = *s == '<' ? 'r' : s[1] == '>' ? 'a' : 'w';
  at = s + (r->mode == 'a' ? 2 : 1);
  if (*at != '&') r->file = file_name();
  else {
    if (at[1] < '0' || at[1] > '2') die("0, 1 or 2 is missing after &");
    r->same = at[1] - '0';
    at += 2;
  }
  return 1;
}

static int list(int run);

/* One command: a group, an if, one of the table's or a program.  With run off
 * it is read and not run. */
static int command(int run) {
  struct redirect r[3];
  int n = 0, code = 0;
  char *text, *out;
  while (blanks(), *at == '@') at++;
  if (!*at || strchr("&|)", *at)) die("a command is missing before: %s", at);

  if (*at == '(') {
    /* The redirections of a group come after it, so it is read twice. */
    char *start = ++at, *end;
    groups++;
    list(0);
    if (*at != ')') die("a ) is missing");
    at++;
    while (blanks(), redirection(r, &n)) continue;
    end = at;
    if (run && !(code = open_redirects(r, n))) {
      at = start;
      code = list(1);
      close_redirects(r, n);
      at = end;
    }
    groups--;
    return code;
  }

  /* All that is left of the line, or of a group, is the if's. */
  if (keyword("if")) {
    int wanted = !keyword("not"), holds;
    if (!keyword("exist")) die("if without exist is not supported: %s", at);
    holds = exists(file_name()) == wanted;
    return list(run && holds);
  }

  /* All that is left of the line is the rem's, a ) and a > too. */
  if (!_strnicmp(at, "rem", 3) && (!at[3] || strchr(BLANKS SEPARATORS "&|<>", at[3]))) {
    at += strlen(at);
    return 0;
  }

  /* The command's text, with ^ and the redirections taken out. */
  out = text = copy_of(at, strlen(at));
  for (int quoted = 0; *at;) {
    if (*at == '"') quoted = !quoted;
    if (!quoted) {
      if (*at == '&' || *at == '|' || (*at == ')' && groups)) break;
      /* A digit before a > names a stream after one of these, and is the text's after
       * another character. */
      int begins = out == text || strchr(BLANKS SEPARATORS "\"()", out[-1]);
      if ((begins || !isdigit((unsigned char)*at)) && redirection(r, &n)) continue;
      if (*at == '^' && !*++at) break;
    }
    *out++ = *at++;
  }
  *out = 0;
  if (!text[strspn(text, BLANKS)]) die("a command is missing beside a redirection");
  if (run && !(code = open_redirects(r, n))) {
    code = run_text(text);
    close_redirects(r, n);
  }
  free(text);
  return code;
}

/* Starts one side of a |, which is a line of its own: what it sets or enters is
 * not the rest of the line's, and an exit ends it alone. */
static HANDLE start_side(const char *text, HANDLE in, HANDLE out) {
  char self[MAX_PATH], *line = malloc(MAX_PATH + strlen(text) + 8);
  DWORD length = GetModuleFileNameA(NULL, self, sizeof self);
  HANDLE process;
  if (!line) die("out of memory");
  if (!length || length >= sizeof self) die("the path of cmd-sh is too long");
  sprintf(line, "\"%s\" /p %s", self, text);
  process = start(self, line, in, out);
  free(line);
  return process;
}

static char *expand(const char *s);

/* A command, or commands joined by |, which run beside each other. */
static int pipeline(int run) {
  HANDLE sides[16], in = (HANDLE)_get_osfhandle(0);
  char *begin = at;
  int n = 0, code = 0;
  command(0);
  if (*at != '|' || at[1] == '|') {
    if (!run) return 0;
    at = begin;
    return command(1);
  }
  for (;;) {
    int more = *at == '|' && at[1] != '|';
    if (run) {
      const DWORD inherit = HANDLE_FLAG_INHERIT;
      HANDLE out = (HANDLE)_get_osfhandle(1), next = NULL;
      char *side = copy_of(begin, at - begin), *again = expand(side);
      if (n == sizeof sides / sizeof *sides) die("too many commands joined by |");
      if (strchr(side, '^') || strcmp(side, again))
        die("a ^ or a %%NAME%% left beside a |, which cmd.exe reads twice, is not supported");
      /* A side inherits its own end of a pipe alone, or the other side would not
       * see the pipe close. */
      if ((more && !CreatePipe(&next, &out, NULL, 0)) ||
          (more && !SetHandleInformation(out, inherit, inherit)) ||
          (n && !SetHandleInformation(in, inherit, inherit)))
        die("cannot make a pipe: error %lu", GetLastError());
      sides[n] = start_side(side, in, out);
      free(side);
      free(again);
      if (n++) CloseHandle(in);
      if (more) CloseHandle(out);
      in = next;
    }
    if (!more) break;
    begin = ++at;
    command(0);
  }
  for (int i = 0; i < n; i++) code = wait_for(sides[i]);
  return code;
}

/* Commands joined by &&, by || and by &, of which && binds the tightest. */
static int ands(int run) {
  int code = pipeline(run);
  while (at[0] == '&' && at[1] == '&') {
    at += 2;
    if (code) pipeline(0);
    else code = pipeline(run);
  }
  return code;
}

static int ors(int run) {
  int code = ands(run);
  while (at[0] == '|' && at[1] == '|') {
    at += 2;
    if (!code) ands(0);
    else code = ands(run);
  }
  return code;
}

/* Up to the end of the line or, inside a group, its ). */
static int list(int run) {
  int code = ors(run);
  for (;;) {
    if (!*at || (*at == ')' && groups)) return code;
    if (*at != '&') die("not understood: %s", at);
    at++;
    blanks();
    if (*at && !(*at == ')' && groups)) code = ors(run);
  }
}

/* The value of a variable, or NULL. */
static char *value_of(const char *name) {
  wchar_t wide[256], *value;
  char *narrowed;
  DWORD n;
  if (!MultiByteToWideChar(CP_ACP, 0, name, -1, wide, 256)) return NULL;
  if (!(n = GetEnvironmentVariableW(wide, NULL, 0))) return NULL;
  if (!(value = malloc(n * sizeof *value))) die("out of memory");
  if (GetEnvironmentVariableW(wide, value, n) >= n) die("%s cannot be read", name);
  narrowed = narrow(value);
  free(value);
  return narrowed;
}

/* The line with %NAME% replaced where the variable is set, and without the
 * backslash and the line's end that make leaves where a recipe goes on in another
 * line.  cmd.exe drops all that comes after another line's end, which is an error
 * here. */
static char *expand(const char *s) {
  static const char *const own[] = {
    "cd", "cmdcmdline", "cmdextversion", "date", "errorlevel", "random", "time",
  };
  size_t size = strlen(s) + 1, n = 0;
  char *out = malloc(size);
  while (out && *s) {
    const char *end = *s == '%' ? strpbrk(s + 1, "%:") : NULL;
    char *value = NULL;
    size_t line_end = strspn(s + (*s == '\\'), "\r\n");
    if (line_end) {
      if (*s != '\\' && s[line_end]) die("more than one line is not supported: %s", s + line_end);
      s += (*s == '\\') + line_end;
      continue;
    }
    if (end && end > s + 1 && strchr(end, '%')) {
      char *name = copy_of(s + 1, end - s - 1);
      value = value_of(name);
      for (size_t i = 0; !value && i < sizeof own / sizeof *own; i++)
        if (!_stricmp(name, own[i])) die("cmd.exe's %%%s%% is not supported", own[i]);
      if (value && *end == ':') die("%%%s:, which takes a part of a variable, is not supported", name);
      free(name);
    }
    if (value) {
      size_t length = strlen(value);
      if ((out = realloc(out, size += length))) memcpy(out + n, value, length);
      n += length;
      s = end + 1;
      free(value);
    } else
      out[n++] = *s++;
  }
  if (!out) die("out of memory");
  out[n] = 0;
  return out;
}

/* What perl gives PERL5SHELL.  It puts a command that has a blank and no quotes of
 * its own in one pair of them.  A program's name in quotes looks the same, and
 * keeps them. */
static char *from_perl(char *line) {
  char path[MAX_PATH], *inside, *name;
  size_t n = strlen(line);
  if (n < 2 || *line != '"' || strchr(line + 1, '"') != line + n - 1) return line;
  inside = copy_of(line + 1, n - 2);
  name = copy_of(inside, n - 2);
  for (char *p = name; *p; p++)
    if (*p == '/') *p = '\\';
  return find(name, path) ? line : inside;
}

/* Opens NUL as each standard stream that cmd-sh was started without.  The C library
 * writes nothing to a stream that began without a file, also when a redirection has
 * put one there, and what cmd-sh starts would get no handle for it. */
static void complete_streams(void) {
  FILE *const streams[] = {stdin, stdout, stderr};
  for (int fd = 0; fd < 3; fd++) {
    if (_get_osfhandle(fd) >= 0) continue;
    _close(fd);
    if (!freopen("NUL", fd ? "w" : "r", streams[fd])) die("cannot open NUL");
  }
}

int main(int argc, char **argv) {
  const char *how = argc > 1 ? argv[1] : "";
  char *line = GetCommandLineA();
  int code = 0, from_make = !strcmp(how, "/c") || !strcmp(how, "-c");
  complete_streams();
  setvbuf(stdout, NULL, _IOFBF, 65536);
  free(narrow(GetCommandLineW())); /* the line is all in the code page */
  if (argc < 3 || (!from_make && strcmp(how, "/x/d/c") && strcmp(how, "/p")))
    die("usage: cmd-sh /c COMMAND or cmd-sh /x/d/c COMMAND, not %s", line);
  if (argc == 3 && from_make) line = argv[2];
  else {
    free(take_word(&line, BLANKS, 0)); /* cmd-sh's own name */
    line += strspn(line, BLANKS) + strlen(how);
    line += strspn(line, BLANKS);
    if (strcmp(how, "/p")) line = from_perl(line);
  }
  if (strcmp(how, "/p")) line = expand(line);
  at = line;
  blanks();
  if (*at) {
    list(0); /* so that an error of syntax comes before anything runs */
    at = line;
    code = list(1);
  }
  flush_output();
  return code;
}
