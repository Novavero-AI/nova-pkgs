cmake_minimum_required(VERSION 3.20)
project(downloaded C)
include(FetchContent)
FetchContent_Declare(cjson
  GIT_REPOSITORY https://github.com/DaveGamble/cJSON.git GIT_TAG v1.7.19
  GIT_SUBMODULES "")
FetchContent_Declare(zlib
  URL https://github.com/madler/zlib/releases/download/v1.3.2/zlib-1.3.2.tar.gz)
cmake_language(EVAL CODE "FetchContent_Declare(words URL \"${CMAKE_SOURCE_DIR}/src/app/../../words\")")
FetchContent_Declare(file URL "${CMAKE_SOURCE_DIR}/file.tar")
FetchContent_Declare(folder URL "${CMAKE_SOURCE_DIR}/folder.tar")
FetchContent_Declare(both URL "${CMAKE_SOURCE_DIR}/it's both.tar")
set(ENABLE_CJSON_TEST OFF CACHE BOOL "")
set(ZLIB_BUILD_TESTING OFF CACHE BOOL "")
FetchContent_MakeAvailable(cjson zlib words file folder both)
if(EXISTS "${words_SOURCE_DIR}/.git")
  message(FATAL_ERROR "words has git's folder")
endif()
file(SIZE "${file_SOURCE_DIR}/words.h" size)
file(SIZE "${folder_SOURCE_DIR}/words.h" size)
file(SIZE "${both_SOURCE_DIR}/words/words.h" size)
file(DOWNLOAD https://raw.githubusercontent.com/lz4/lz4/v1.10.0/lib/lz4.h
  "${words_SOURCE_DIR}/lz4.h"
  EXPECTED_HASH SHA256=26b82efc53d1570f3b54eef02e9c4764c1ad374ff03cac04e2ced5ea4d4c552f)
add_executable(downloaded src/app/main.c)
target_include_directories(downloaded PRIVATE "${cjson_SOURCE_DIR}" "${words_SOURCE_DIR}")
target_link_libraries(downloaded cjson ZLIB::ZLIB)
