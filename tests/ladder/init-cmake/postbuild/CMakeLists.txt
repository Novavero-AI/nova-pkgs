cmake_minimum_required(VERSION 3.20)
project(postbuild C)
add_executable(postbuild main.c)
add_custom_command(TARGET postbuild POST_BUILD
  COMMAND "${CMAKE_COMMAND}" -E copy "${CMAKE_SOURCE_DIR}/main.c" levels.dat)
install(FILES "${CMAKE_BINARY_DIR}/levels.dat" DESTINATION bin)
install(TARGETS postbuild)
