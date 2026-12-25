/* port.h -- what the port's C files share with one another, and with the
   probe that tests fork.  bash sees only the headers under include/. */

#ifndef BASH_W32_PORT_H
#define BASH_W32_PORT_H

#include <windows.h>
#include <sys/types.h>
#include <w32compat.h>

/* Per-process state that fork leaves alone.  A forked copy reads its
   parent's .data and .bss over its own, so a variable that belongs to the
   process and not to the shell's memory, such as the table of its children,
   goes in the section the linker places after the end of .data and the copy
   does not cover. */
#define W32_NO_COPY __attribute__ ((section (".data_cygwin_nocopy")))

/* ---------------------------------------------------------------------- */
/* The shell region (fork.c)                                              */
/* ---------------------------------------------------------------------- */

/* The region is one reservation made at the same address in every process
   that runs the shell: an unmapped guard, the shell's stack and then bash's
   heap, in that order, so that a stack overflow faults and does not write
   the heap. */
#define SHELL_GUARD_BYTES ((SIZE_T) 0x10000)
#define SHELL_STACK_BYTES ((SIZE_T) 8 << 20)
#define SHELL_HEAP_BYTES ((SIZE_T) 4 << 30)
#define SHELL_REGION_BYTES (SHELL_GUARD_BYTES + SHELL_STACK_BYTES + SHELL_HEAP_BYTES)

/* Where the region is reserved when that address is free: 16 TiB, far from
   where a new process puts its image, heaps, stacks and system libraries.
   Where it is not free the region goes wherever Windows puts it, and fork
   moves a copy's region to wherever the parent's is. */
#define SHELL_PREFERRED_BASE ((char *) 0x100000000000ULL)

/* The region's heap, reserved with the region on the first call, and its
   size in *SIZE; or 0 where the region cannot be reserved. */
extern char *w32_shell_heap (SIZE_T *size);

/* Commit the first BYTES of the heap, rounded up to pages, and decommit the
   rest; or -1 with errno set. */
extern int w32_shell_heap_commit (SIZE_T bytes);

/* The shell stack's lowest and highest addresses, committed in full; or -1
   with errno set. */
extern int w32_shell_stack (char **low, char **high);

/* Tell Windows that the running thread's stack is LOW up to HIGH. */
extern void w32_adopt_stack (char *low, char *high);

/* ---------------------------------------------------------------------- */
/* Making a copy of the shell (fork.c)                                    */
/* ---------------------------------------------------------------------- */

/* Run the copy's side of fork when the environment says this process was
   started to be one, and return only when it does not. */
extern void w32_fork_child (void);

/* fork, but with a child that must find the image loaded at IMAGE_BASE:
   fork gives its own address, and a test gives another to see fork fail. */
extern pid_t w32_fork_expecting (const void *image_base);

/* The exit code of the child that last failed to become a copy, or the
   result of waiting for it where it did not exit; 0 before the first
   failure. */
extern DWORD w32_fork_failure;

/* The shell itself, which main.c runs on the shell stack. */
extern int w32_bash_main (int argc, char **argv, char **envp);

/* ---------------------------------------------------------------------- */
/* Descriptors and files (io.c)                                           */
/* ---------------------------------------------------------------------- */

/* The errno that a Windows error code stands for. */
extern int w32_errno_from_error (DWORD error);

/* ---------------------------------------------------------------------- */
/* Starting processes (proc.c)                                            */
/* ---------------------------------------------------------------------- */

/* The handles beyond descriptors that a launch can pass. */
#define LAUNCH_EXTRA_HANDLES 2

/* The bytes InitializeProcThreadAttributeList needs for the one attribute a
   launch has, with room to spare; w32_launch_open fails where it needs more. */
#define LAUNCH_ATTRIBUTE_BYTES 128

enum launch_kind
{
  /* A program: it inherits the descriptors that do not close on exec, but
     those the caller excludes. */
  LAUNCH_EXEC,
  /* A copy of the shell: it inherits every descriptor. */
  LAUNCH_FORK
};

/* What a process is created with so that it inherits descriptors the way
   the UCRT passes them: a handle for each, listed in the process's startup
   information, and the flags that say how each opens. */
struct launch
{
  HANDLE handles[W32_MAX_FDS];
  HANDLE inherited[W32_MAX_FDS + LAUNCH_EXTRA_HANDLES];
  unsigned char flags[W32_MAX_FDS];
  unsigned char reserved[sizeof (int) + W32_MAX_FDS * (1 + sizeof (HANDLE))];
  void *attributes[LAUNCH_ATTRIBUTE_BYTES / sizeof (void *)];
  int nfds, ninherited;

  /* For the process's STARTUPINFO: the standard handles, lpReserved2 and its
     size, and the attribute list, which is 0 where nothing is inherited. */
  HANDLE standard[3];
  WORD reserved_bytes;
  LPPROC_THREAD_ATTRIBUTE_LIST attribute_list;
};

/* Make the descriptors' inheritable handles for a process of KIND, with
   NEXTRA handles of EXTRA, which are inheritable already, listed beside
   them; NEXTRA is at most LAUNCH_EXTRA_HANDLES.  EXCLUDE and NEXCLUDE are as
   w32_spawnve's.  Returns 0, or -1 with errno set and nothing made. */
extern int w32_launch_open (struct launch *launch, enum launch_kind kind,
			    const unsigned char *exclude, int nexclude,
			    const HANDLE *extra, int nextra);

/* Close what w32_launch_open made, the descriptors' handles included but
   not EXTRA. */
extern void w32_launch_close (struct launch *launch);

/* Whether the shell has as many unreaped children as it can wait for. */
extern int w32_children_full (void);

/* Keep PROCESS, the process with id PID, as a child until waitpid reaps it. */
extern void w32_child_add (DWORD pid, HANDLE process);

/* ---------------------------------------------------------------------- */
/* Signals (signals.c)                                                    */
/* ---------------------------------------------------------------------- */

/* Register with the UCRT again the handlers that the shell's own table
   holds, in a process whose UCRT has registered none. */
extern void w32_signals_reregister (void);

/* The event that is set once a handler has run after this call, for a wait
   that a signal ends, or 0 where Windows has none to give. */
extern HANDLE w32_next_signal (void);

#endif /* BASH_W32_PORT_H */
