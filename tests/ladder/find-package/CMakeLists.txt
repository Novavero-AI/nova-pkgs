cmake_minimum_required(VERSION 3.22)
project(find-package-check C CXX)

if(PROGRAM STREQUAL "glfw")
  find_package(glfw3 REQUIRED)
  add_executable(check glfw.c)
  target_link_libraries(check PRIVATE glfw)
elseif(PROGRAM STREQUAL "glm")
  find_package(glm REQUIRED)
  add_executable(check glm.cc)
  target_link_libraries(check PRIVATE glm::glm)
endif()

install(TARGETS check)
