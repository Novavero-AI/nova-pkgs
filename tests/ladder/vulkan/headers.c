/* Says which version of Vulkan the headers are of.  */
#include <stdio.h>
#include <vulkan/vulkan.h>

int
main (void)
{
  uint32_t version = VK_HEADER_VERSION_COMPLETE;

  printf ("Vulkan headers %u.%u.%u\n", VK_API_VERSION_MAJOR (version),
          VK_API_VERSION_MINOR (version), VK_API_VERSION_PATCH (version));
  return 0;
}
