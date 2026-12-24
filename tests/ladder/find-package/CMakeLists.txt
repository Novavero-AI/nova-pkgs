cmake_minimum_required(VERSION 3.22)
project(find-package-check C)

if(PROGRAM STREQUAL "glfw")
  find_package(glfw3 REQUIRED)
  add_executable(check glfw.c)
  target_link_libraries(check PRIVATE glfw)
endif()

install(TARGETS check)
