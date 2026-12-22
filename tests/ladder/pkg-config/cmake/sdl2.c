/* Asks SDL2.dll its version, which SDL.h's macros say of the headers alone.
   sdl2.pc has main called from SDL2main's WinMain, and -mwindows gives the
   program no console, so what it prints is seen where its output is a file or
   a pipe.  */
#include <SDL.h>
#include <stdio.h>

int
main (int argc, char *argv[])
{
  SDL_version linked;

  (void) argc;
  (void) argv;
  SDL_GetVersion (&linked);
  if (SDL_Init (0) != 0)
    return 1;
  SDL_Quit ();
  printf ("SDL %d.%d.%d, built for %d.%d.%d\n", linked.major, linked.minor, linked.patch,
          SDL_MAJOR_VERSION, SDL_MINOR_VERSION, SDL_PATCHLEVEL);
  return 0;
}
