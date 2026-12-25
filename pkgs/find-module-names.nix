# The package of each name that a project gives find_package, and that no
# package installs a file for, so that library-names.json cannot have it: CMake
# finds these with a module of its own, Find<name>.cmake.
{
  # The module looks for the package's program or library itself.
  PkgConfig = "pkg-config";
  Python = "python3";
  Python3 = "python3";
  Vulkan = "vulkan-loader";
  ZLIB = "zlib";

  # The toolchain has what the module looks for, so a recipe needs no package.
  ODBC = null;
  OpenGL = null;
  Threads = null;
}
