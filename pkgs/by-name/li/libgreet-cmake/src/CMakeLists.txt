# libgreet as a DLL, built and installed by CMake: greet.dll in bin, its
# import library in lib, greet.h in include, and the CMake package files
# that let another project find it with find_package(greet).
cmake_minimum_required(VERSION 3.16)
project(greet VERSION 1.0 LANGUAGES C)

include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

add_library(greet SHARED greet.c)
target_compile_definitions(greet PRIVATE GREET_BUILDING)
target_include_directories(greet PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>
  $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>)
set_target_properties(greet PROPERTIES PREFIX "")

install(TARGETS greet EXPORT greetTargets
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
  LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
  ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR})
install(FILES greet.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
install(EXPORT greetTargets NAMESPACE greet::
  DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/greet)

configure_package_config_file(cmake/greetConfig.cmake.in
  ${CMAKE_CURRENT_BINARY_DIR}/greetConfig.cmake
  INSTALL_DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/greet)
write_basic_package_version_file(${CMAKE_CURRENT_BINARY_DIR}/greetConfigVersion.cmake
  COMPATIBILITY SameMajorVersion)
install(FILES
  ${CMAKE_CURRENT_BINARY_DIR}/greetConfig.cmake
  ${CMAKE_CURRENT_BINARY_DIR}/greetConfigVersion.cmake
  DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/greet)
