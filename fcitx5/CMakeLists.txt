cmake_minimum_required(VERSION 3.21)
project(mushin-fcitx5 LANGUAGES CXX)
include(GNUInstallDirs)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Fcitx5Core 5.1 REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(systemd REQUIRED IMPORTED_TARGET libsystemd)

add_library(mushin MODULE mushin.cpp)
target_compile_options(mushin PRIVATE -Wall -Wextra)
target_link_libraries(mushin PRIVATE Fcitx5::Core PkgConfig::systemd)

install(TARGETS mushin DESTINATION ${CMAKE_INSTALL_LIBDIR}/fcitx5)
install(FILES addon.conf DESTINATION ${CMAKE_INSTALL_DATADIR}/fcitx5/addon RENAME mushin.conf)
install(FILES inputmethod.conf DESTINATION ${CMAKE_INSTALL_DATADIR}/fcitx5/inputmethod RENAME mushin.conf)
