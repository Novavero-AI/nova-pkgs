# A program that links the packages MODULES names, which FindPkgConfig finds
# with pkg-config, as tests/ladder/pkg-config.nix's programs are built.
# PROGRAM names its source.
cmake_minimum_required(VERSION 3.10)
project(pkg-config-check C)

find_package(PkgConfig REQUIRED)
pkg_check_modules(DEPENDENCY REQUIRED IMPORTED_TARGET ${MODULES})

add_executable(${PROGRAM} ${PROGRAM}.c)
target_link_libraries(${PROGRAM} PRIVATE PkgConfig::DEPENDENCY)

install(TARGETS ${PROGRAM})
