#include <SDL.h>
#include <stdio.h>

/* sdl2.pc gives the program no console, so what it prints goes to the pipe it
   is started with. */
int main(int argc, char **argv) {
  SDL_version v;
  (void)argc;
  (void)argv;
  SDL_SetHint(SDL_HINT_VIDEODRIVER, "dummy");
  if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_TIMER) != 0) return 1;
  SDL_GetVersion(&v);
  printf("SDL %d.%d.%d starts\n", v.major, v.minor, v.patch);
  SDL_Quit();
  return 0;
}
