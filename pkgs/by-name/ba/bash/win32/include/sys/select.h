/* sys/select.h -- select, which Windows has for sockets alone.  The port's,
   in io.c, answers for reads of the descriptors bash has. */

#ifndef BASH_W32_SYS_SELECT_H
#define BASH_W32_SYS_SELECT_H

#include <string.h>
#include <sys/time.h>
#include <w32compat.h>

#define FD_SETSIZE W32_MAX_FDS

typedef struct
{
  unsigned char member[FD_SETSIZE];
} fd_set;

#define FD_ZERO(set)		memset ((set), 0, sizeof (fd_set))
#define FD_SET(fd, set)		((set)->member[fd] = 1)
#define FD_CLR(fd, set)		((set)->member[fd] = 0)
#define FD_ISSET(fd, set)	((set)->member[fd])

extern int select (int, fd_set *, fd_set *, fd_set *, struct timeval *);

#endif /* BASH_W32_SYS_SELECT_H */
