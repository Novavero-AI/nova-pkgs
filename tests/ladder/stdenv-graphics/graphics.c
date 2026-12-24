/* Calls a function of each DLL a game draws, plays and reads its controls
   with.  What they answer depends on the machine, which may have no display,
   sound card or controller, so the program prints only that they were
   called.  */
#define COBJMACROS
#define DIRECTINPUT_VERSION 0x0800
#define INITGUID
#include <windows.h>
#include <GL/gl.h>
#include <GL/glu.h>
#include <d3d11.h>
#include <d3d9.h>
#include <dinput.h>
#include <dsound.h>
#include <dxgi.h>
#include <stdio.h>
#include <xinput.h>

int
main (void)
{
  IDirect3D9 *d3d9;
  ID3D11Device *d3d11 = NULL;
  IDXGIFactory1 *dxgi = NULL;
  IDirectInput8W *input = NULL;
  IDirectSound8 *sound = NULL;
  XINPUT_STATE state;

  glGetError ();
  gluErrorString (GL_NO_ERROR);
  d3d9 = Direct3DCreate9 (D3D_SDK_VERSION);
  if (d3d9 != NULL)
    IDirect3D9_Release (d3d9);
  if (SUCCEEDED (D3D11CreateDevice (NULL, D3D_DRIVER_TYPE_WARP, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d3d11, NULL, NULL)))
    ID3D11Device_Release (d3d11);
  if (SUCCEEDED (CreateDXGIFactory1 (&IID_IDXGIFactory1, (void **) &dxgi)))
    IDXGIFactory1_Release (dxgi);
  if (SUCCEEDED (DirectInput8Create (GetModuleHandleW (NULL), DIRECTINPUT_VERSION, &IID_IDirectInput8W, (void **) &input, NULL)))
    IDirectInput8_Release (input);
  if (SUCCEEDED (DirectSoundCreate8 (NULL, &sound, NULL)))
    IDirectSound8_Release (sound);
  XInputGetState (0, &state);
  puts ("OpenGL, Direct3D, DirectInput, DirectSound and XInput were called");
  return 0;
}
