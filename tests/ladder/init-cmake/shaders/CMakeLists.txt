cmake_minimum_required(VERSION 3.22)
project(shaders C)

find_package(Vulkan 1.1 REQUIRED COMPONENTS glslc)
find_package(SPIRV-Tools REQUIRED)

foreach(shader triangle.vert colour.hlsl)
  set(words "${CMAKE_CURRENT_BINARY_DIR}/${shader}.inc")
  add_custom_command(
    OUTPUT "${words}"
    COMMAND Vulkan::glslc --target-env=vulkan1.1 -O -mfmt=c -MD -MF "${words}.d" -o "${words}"
            "${CMAKE_CURRENT_SOURCE_DIR}/${shader}"
    DEPENDS "${shader}"
    DEPFILE "${words}.d")
  list(APPEND outputs "${words}")
endforeach()

add_executable(shaders main.c ${outputs})
target_include_directories(shaders PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
target_link_libraries(shaders PRIVATE SPIRV-Tools-shared)
install(TARGETS shaders)
