cmake_minimum_required(VERSION 3.22)
project(vulkan-check C)

add_executable(${PROGRAM} ${PROGRAM}.c)

if(PROGRAM STREQUAL "headers")
  find_package(VulkanHeaders CONFIG REQUIRED)
  target_link_libraries(${PROGRAM} PRIVATE Vulkan::Headers)
endif()

install(TARGETS ${PROGRAM})
