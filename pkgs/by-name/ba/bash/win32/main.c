/* main.c -- the program's main, for a shell that forks.

   A copy of the shell made by fork reads the parent's stack, which has to
   be at the same addresses in the copy.  The stack Windows gives a program
   is placed by Windows, so this main puts the shell on the stack of the
   shell region (fork.c), which every process reserves at the same place,
   and calls the shell's own main, w32_bash_main, there.  A process that
   fork started is not run from the top: w32_fork_child makes it its
   parent's copy and resumes it inside fork.

   This is a file of its own, outside libw32.a, so that a program that links
   the library without being the shell, as configure's test programs do, has
   a main of its own. */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "port.h"

#if !defined (__x86_64__)
#  error "main.c switches stacks with x86-64 instructions"
#endif

/* The Win64 calling convention has the caller reserve 32 bytes at the stack
   pointer for the callee to spill its register arguments into.  They have to
   lie inside the shell stack, whose end is where the heap's first byte is,
   so the call is made that far below the end.  The end is aligned to 16
   bytes, as a call needs. */
#define ENTRY_SHADOW_BYTES 32

/* What the shell is started with, kept on Windows' stack, which the shell
   leaves and does not come back to. */
struct start
{
  int argc;
  char **argv;
  char **envp;
  char *stack_low, *stack_high;
};

/* The shell's main, inside the scope of an exception filter, in the
   form mingw's C runtime startup gives the frame that calls main.  A
   fault in the shell is dispatched up the shell stack, whose frames end
   here: the frame under this one is main's, on Windows' stack, outside
   the bounds the thread now holds, so a handler registered by main's
   own caller is never found and the exception would end the process
   with its raw status.  The scope is _gnu_exception_handler, mingw's
   filter, which runs the handler the UCRT's signal holds for SIGSEGV,
   SIGILL and SIGFPE and resumes the shell, or answers that it has none,
   and then the exception ends the process as before.  The two assembly
   statements put the scope's labels around the call and register the
   handler for this function's unwind information, as .seh_handler and
   .seh_handlerdata do for the code between the labels. */
static int __attribute__ ((noinline))
run_shell (const struct start *start)
{
  int status = 255;

  __asm__ ("\t.l_shell_start:\n");
  status = w32_bash_main (start->argc, start->argv, start->envp);
  __asm__ ("\tnop\n"
	   "\t.l_shell_end: nop\n"
	   "\t.seh_handler __C_specific_handler, @except\n"
	   "\t.seh_handlerdata\n"
	   "\t.long 1\n"
	   "\t.rva .l_shell_start, .l_shell_end, _gnu_exception_handler, .l_shell_end\n"
	   "\t.text");
  return status;
}

/* The shell's first function, on the shell stack.  It exits with what the
   shell's main returns, as the C runtime's startup does with main's. */
static void __attribute__ ((noreturn))
shell_entry (const struct start *start)
{
  w32_adopt_stack (start->stack_low, start->stack_high);
  exit (run_shell (start));
}

/* Windows ignores the case of a variable's name and calls its search path
   Path, so that is what the shell finds where cmd.exe or a service starts
   it.  The shell reads PATH alone: name it so in ENVP, unless both are
   there. */
static void
name_search_path (char **envp)
{
  static const char name[] = "PATH=";
  const size_t length = sizeof (name) - 1;
  char *path;

  path = 0;
  for (; *envp; envp++)
    {
      if (strncmp (*envp, name, length) == 0)
	return;
      if (_strnicmp (*envp, name, length) == 0)
	path = *envp;
    }
  if (path)
    memcpy (path, name, length);
}

int
main (int argc, char **argv, char **envp)
{
  struct start start;

  w32_fork_child ();
  name_search_path (envp);

  start.argc = argc;
  start.argv = argv;
  start.envp = envp;
  if (w32_shell_stack (&start.stack_low, &start.stack_high) != 0)
    {
      fprintf (stderr, "%s: cannot allocate the shell stack\n", argc > 0 ? argv[0] : "shell");
      return 1;
    }

  /* The stack pointer is set and the call made in one statement, so that
     no compiled code runs on the new stack with the old frame's addressing.
     START goes in rcx, where the callee reads its first argument.
     shell_entry does not return. */
  __asm__ volatile ("movq %0, %%rsp\n\t"
		    "call *%1\n\t"
		    "int3"
		    :
		    : "r" (start.stack_high - ENTRY_SHADOW_BYTES), "r" (shell_entry), "c" (&start)
		    : "memory");
  __builtin_unreachable ();
}
