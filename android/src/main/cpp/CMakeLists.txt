cmake_minimum_required(VERSION 3.31)
project(minomo C CXX)

# デバッグ用の APK でも、推論の速さを変えない
set(CMAKE_BUILD_TYPE Release)
set(BUILD_SHARED_LIBS OFF)
set(GGML_NATIVE OFF)
set(GGML_OPENMP OFF)
foreach(target COMMON TOOLS EXAMPLES SERVER APP TESTS)
  set(LLAMA_BUILD_${target} OFF)
endforeach()
if(ANDROID_ABI STREQUAL arm64-v8a)
  # 積和命令 (i8mm) の無い CPU では、SIGILL で終了する
  set(GGML_CPU_ARM_ARCH armv8.2-a+dotprod+i8mm)
endif()
add_subdirectory(${MINOMO_LLAMA} llama EXCLUDE_FROM_ALL)

cmake_path(SET repository NORMALIZE ${CMAKE_CURRENT_SOURCE_DIR}/../../../..)
set(moon_dir ${CMAKE_CURRENT_BINARY_DIR}/moon)
set(moon_lib ${moon_dir}/native/release/build/aster-void/minomo/cmd/android/android.a)
find_program(MOON moon REQUIRED)
get_filename_component(toolchain ${CMAKE_C_COMPILER} DIRECTORY)
add_custom_target(moon_build
  COMMAND ${CMAKE_COMMAND} -E env
    MOON_CC=${toolchain}/${CMAKE_LIBRARY_ARCHITECTURE}${ANDROID_PLATFORM_LEVEL}-clang
    MOON_AR=${CMAKE_AR}
    CPATH=${MINOMO_LLAMA}/include:${MINOMO_LLAMA}/ggml/include
    ${MOON} build --quiet --release --target native --target-dir ${moon_dir} src/cmd/android
  BYPRODUCTS ${moon_lib}
  WORKING_DIRECTORY ${repository}
  VERBATIM)

add_library(minomo SHARED jni.c)
add_dependencies(minomo moon_build)
file(SIZE ${MINOMO_DICTIONARY} dictionary_size)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${MINOMO_DICTIONARY})
set_property(SOURCE jni.c PROPERTY OBJECT_DEPENDS ${MINOMO_DICTIONARY} ${MINOMO_MODEL})
target_compile_definitions(minomo PRIVATE
  MINOMO_MODEL="${MINOMO_MODEL}"
  MINOMO_DICTIONARY="${MINOMO_DICTIONARY}"
  MINOMO_DICTIONARY_SIZE=${dictionary_size})
get_filename_component(moon_home ${MOON} DIRECTORY)
target_include_directories(minomo PRIVATE ${moon_home}/../include)
target_compile_options(minomo PRIVATE -std=gnu23 -Wall -Wextra -fvisibility=hidden)
target_link_libraries(minomo PRIVATE ${moon_lib} llama log)
target_link_options(minomo PRIVATE
  -Wl,--wrap=llama_model_load_from_file -Wl,--exclude-libs,ALL -Wl,--gc-sections)
