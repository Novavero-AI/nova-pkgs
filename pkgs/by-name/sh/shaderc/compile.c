/* Compiles the shader named on the command line with libshaderc, for the check of
   the package, and prints how many bytes it comes to, or what is wrong with it.  */
#include <shaderc/shaderc.h>
#include <stdio.h>

int
main (int argc, char **argv)
{
  static char text[4096];
  FILE *file = argc == 2 ? fopen (argv[1], "rb") : NULL;
  shaderc_compiler_t compiler = shaderc_compiler_initialize ();
  shaderc_compile_options_t options = shaderc_compile_options_initialize ();
  shaderc_compilation_result_t result;
  int failed;

  if (file == NULL || compiler == NULL || options == NULL)
    return 2;
  shaderc_compile_options_set_optimization_level (
      options, shaderc_optimization_level_performance);
  result = shaderc_compile_into_spv (
      compiler, text, fread (text, 1, sizeof text, file),
      shaderc_glsl_fragment_shader, argv[1], "main", options);
  failed = shaderc_result_get_compilation_status (result)
           != shaderc_compilation_status_success;
  if (failed)
    printf ("%s", shaderc_result_get_error_message (result));
  else
    printf ("%u bytes\n", (unsigned) shaderc_result_get_length (result));
  shaderc_result_release (result);
  shaderc_compile_options_release (options);
  shaderc_compiler_release (compiler);
  fclose (file);
  return failed;
}
