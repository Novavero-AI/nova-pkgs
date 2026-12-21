# A C++ program that finds libgreet-cmake with find_package, as the CMake
# package files it installs describe it, and links its DLL.
cmake_minimum_required(VERSION 3.16)
project(greeter-cmake VERSION 1.0 LANGUAGES CXX)

find_package(greet 1.0 REQUIRED CONFIG)

add_executable(greeter-cmake main.cpp)
target_link_libraries(greeter-cmake PRIVATE greet::greet)
target_compile_features(greeter-cmake PRIVATE cxx_std_17)

include(GNUInstallDirs)
install(TARGETS greeter-cmake RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
