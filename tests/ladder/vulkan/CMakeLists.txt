cmake_minimum_required(VERSION 3.22)
project(vulkan-check C)

add_executable(${PROGRAM} ${PROGRAM}.c)

if(PROGRAM STREQUAL "headers")
  find_package(VulkanHeaders CONFIG REQUIRED)
  target_link_libraries(${PROGRAM} PRIVATE Vulkan::Headers)
elseif(PROGRAM STREQUAL "loader")
  find_package(Vulkan 1.1 REQUIRED)
  target_link_libraries(${PROGRAM} PRIVATE Vulkan::Vulkan)
endif()

install(TARGETS ${PROGRAM})
