/* Says of each shader, which glslc has compiled to words of SPIR-V, whether
   SPIRV-Tools finds it one that Vulkan 1.1 takes.  */
#include <spirv-tools/libspirv.h>
#include <stdio.h>

static const uint32_t triangle[] =
#include "triangle.vert.inc"
    ;
static const uint32_t colour[] =
#include "colour.hlsl.inc"
    ;

static int
check (const char *name, const uint32_t *words, size_t count)
{
  spv_context context = spvContextCreate (SPV_ENV_VULKAN_1_1);
  spv_const_binary_t module = { words, count };
  spv_diagnostic said = NULL;
  int valid = spvValidate (context, &module, &said) == SPV_SUCCESS;

  printf ("%s: SPIR-V %u.%u, %s\n", name, words[1] >> 16, words[1] >> 8 & 0xff,
          valid ? "valid" : said->error);
  spvDiagnosticDestroy (said);
  spvContextDestroy (context);
  return valid;
}

int
main (void)
{
  int glsl = check ("GLSL", triangle, sizeof triangle / sizeof *triangle);
  int hlsl = check ("HLSL", colour, sizeof colour / sizeof *colour);

  return !(glsl && hlsl);
}
