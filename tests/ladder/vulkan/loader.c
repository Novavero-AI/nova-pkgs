/* Asks the loader its version, which needs no GPU, and Windows which file it
   loaded the loader from.  */
#include <stdio.h>
#include <vulkan/vulkan.h>
#include <windows.h>

int
main (void)
{
  uint32_t version;
  char path[MAX_PATH];
  HMODULE loader = GetModuleHandleA ("vulkan-1.dll");

  if (vkEnumerateInstanceVersion (&version) != VK_SUCCESS || loader == NULL
      || GetModuleFileNameA (loader, path, sizeof path) == 0)
    return 1;
  printf ("Vulkan loader %u.%u.%u from %s\n", VK_API_VERSION_MAJOR (version),
          VK_API_VERSION_MINOR (version), VK_API_VERSION_PATCH (version), path);
  return 0;
}
