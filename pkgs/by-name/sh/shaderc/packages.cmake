# glslang and SPIRV-Tools as shaderc's own CMake files name them.  shaderc builds
# them from third_party/ only where a project that includes it has not defined them.
find_package(glslang REQUIRED CONFIG)
foreach(target glslang::glslang glslang::SPIRV SPIRV-Tools-static)
  string(REGEX REPLACE "^glslang::|-static$" "" name "${target}")
  add_library(${name} INTERFACE IMPORTED)
  target_link_libraries(${name} INTERFACE ${target})
endforeach()

# A directory of headers that shaderc includes as SPIRV/GlslangToSpv.h.
get_target_property(headers glslang::glslang INTERFACE_INCLUDE_DIRECTORIES)
set(glslang_SOURCE_DIR "${headers}/glslang")
