cmake_minimum_required(VERSION 3.16)
project(aurora-bricks VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(SDL3 REQUIRED CONFIG)

add_executable(aurora-bricks WIN32 main.cpp)
target_compile_options(aurora-bricks PRIVATE -Wall -Wextra -Werror)
target_link_libraries(aurora-bricks PRIVATE SDL3::SDL3)
install(TARGETS aurora-bricks)
