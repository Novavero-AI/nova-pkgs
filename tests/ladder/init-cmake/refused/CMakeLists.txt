cmake_minimum_required(VERSION 3.20)
project(refused C)
include(FetchContent)
FetchContent_Declare(words URL https://example.invalid/words.zip
  PATCH_COMMAND patch)
FetchContent_Declare(link URL "${CMAKE_SOURCE_DIR}/link")
FetchContent_Declare(linked URL "${CMAKE_SOURCE_DIR}/link/words.h")
FetchContent_Declare(git URL "${CMAKE_SOURCE_DIR}/.Git/config")
FetchContent_Declare(inner URL "${CMAKE_SOURCE_DIR}/words/.git/config")
FetchContent_MakeAvailable(link linked git inner words)
file(DOWNLOAD https://raw.githubusercontent.com/lz4/lz4/v1.10.0/lib/lz4.h
  "${words_SOURCE_DIR}/lz4.h"
  EXPECTED_HASH SHA256=26b82efc53d1570f3b54eef02e9c4764c1ad374ff03cac04e2ced5ea4d4c552f)
file(GLOB needs "*.cmake")
include("${needs}")
