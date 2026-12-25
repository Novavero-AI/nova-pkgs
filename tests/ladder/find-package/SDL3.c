/* Draws a blue point on a window of SDL's offscreen driver, which needs no
   display, with the software renderer, and reads the point back.  */
#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#include <stdio.h>

int
main (int argc, char *argv[])
{
  int version = SDL_GetVersion ();
  SDL_Window *window;
  SDL_Renderer *renderer;
  SDL_Surface *drawn;
  Uint8 red, green, blue;

  (void) argc;
  (void) argv;
  SDL_SetHint (SDL_HINT_VIDEO_DRIVER, "offscreen");
  SDL_SetHint (SDL_HINT_RENDER_DRIVER, "software");
  if (!SDL_Init (SDL_INIT_VIDEO)
      || !SDL_CreateWindowAndRenderer ("check", 64, 48, 0, &window, &renderer)
      || !SDL_SetRenderDrawColor (renderer, 0, 0, 255, 255)
      || !SDL_RenderPoint (renderer, 3, 4)
      || (drawn = SDL_RenderReadPixels (renderer, NULL)) == NULL
      || !SDL_ReadSurfacePixel (drawn, 3, 4, &red, &green, &blue, NULL))
    {
      printf ("%s\n", SDL_GetError ());
      return 1;
    }
  printf ("SDL %d.%d.%d, %s, %s, %dx%d, blue %d\n", SDL_VERSIONNUM_MAJOR (version),
          SDL_VERSIONNUM_MINOR (version), SDL_VERSIONNUM_MICRO (version),
          SDL_GetCurrentVideoDriver (), SDL_GetRendererName (renderer), drawn->w, drawn->h, blue);
  SDL_DestroySurface (drawn);
  SDL_Quit ();
  return 0;
}
