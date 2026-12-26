/* dirent.h -- a directory's entries, which io.c reads as UTF-16.  MinGW-w64's
   readdir has the UCRT write each name into 260 bytes, and the UCRT ends the
   program at a longer one, which a name of 87 letters can be in UTF-8. */

#ifndef BASH_W32_DIRENT_H
#define BASH_W32_DIRENT_H

/* The most bytes a name takes, its NUL among them: Windows gives it 260 UTF-16
   units, and none takes more than three bytes in UTF-8. */
#define W32_NAME_BYTES (3 * 260)

struct dirent
{
  char d_name[W32_NAME_BYTES];
};

typedef struct w32_dir DIR;

extern DIR *w32_opendir (const char *);
extern struct dirent *w32_readdir (DIR *);
extern int w32_closedir (DIR *);

#define opendir(name)	w32_opendir (name)
#define readdir(dir)	w32_readdir (dir)
#define closedir(dir)	w32_closedir (dir)

#endif /* BASH_W32_DIRENT_H */
