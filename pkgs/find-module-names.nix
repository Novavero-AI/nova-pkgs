# The package of each name that a project gives find_package, and that no
# package installs a file for, so that library-names.json cannot have it: CMake
# finds these with a module of its own, Find<name>.cmake.
{
  # The module looks for the package's program or library itself.
  BZip2 = "bzip2";
  Freetype = "freetype";
  LibLZMA = "xz";
  PkgConfig = "pkg-config";
  Python = "python3";
  Python3 = "python3";
  SQLite3 = "sqlite";
  Vulkan = "vulkan-loader";
  ZLIB = "zlib";

  # A component of the module that is in a package of its own, by the name of the
  # target that the module makes for it.
  "Vulkan::SPIRV-Tools" = "spirv-tools";
  "Vulkan::glslang" = "glslang";
  "Vulkan::glslangValidator" = "glslang";
  "Vulkan::glslc" = "shaderc";
  "Vulkan::shaderc_combined" = "shaderc";

  # The toolchain has what the module looks for, so a recipe needs no package.
  ODBC = null;
  OpenGL = null;
  Threads = null;
}
