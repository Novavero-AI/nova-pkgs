/* Starts GLFW and asks the DLL its version and what it was built with, none of
   which needs a window.  */
#include <GLFW/glfw3.h>
#include <stdio.h>

int
main (void)
{
  if (!glfwInit ())
    return 1;
  printf ("GLFW %s\n", glfwGetVersionString ());
  glfwTerminate ();
  return 0;
}
