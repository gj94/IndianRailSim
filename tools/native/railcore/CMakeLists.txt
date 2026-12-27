cmake_minimum_required(VERSION 3.17)
project(railcore CXX)

# godot-cpp is not in the repository: clone tag 10.0.0-stable (or later) into
# .local/native/godot-cpp, or pass -DGODOT_CPP_DIR=<path>.
set(GODOT_CPP_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../../.local/native/godot-cpp" CACHE PATH "godot-cpp checkout")
set(GODOTCPP_TARGET "template_release" CACHE STRING "")
set(GODOTCPP_API_VERSION "4.7" CACHE STRING "")
add_subdirectory("${GODOT_CPP_DIR}" godot-cpp)

add_library(railcore SHARED src/register_types.cpp src/rail_core.cpp src/rail_core.h src/rail_track.cpp src/rail_track.h src/rail_forecast.cpp src/rail_forecast.h src/rail_ground.cpp src/rail_ground.h src/rail_thread.cpp src/rail_thread.h)
if(MSVC)
    # Bit-identical results with the script: strict IEEE arithmetic, no contraction.
    target_compile_options(railcore PRIVATE /fp:precise)
endif()
target_link_libraries(railcore PRIVATE godot-cpp)
set_target_properties(
    railcore
    PROPERTIES
        CXX_STANDARD 17
        CXX_EXTENSIONS OFF
        RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_CURRENT_SOURCE_DIR}/../../../.local/native_bin>"
        LIBRARY_OUTPUT_DIRECTORY "$<1:${CMAKE_CURRENT_SOURCE_DIR}/../../../.local/native_bin>"
        PDB_OUTPUT_DIRECTORY "$<1:${CMAKE_CURRENT_SOURCE_DIR}/../../../.local/native_bin>"
        OUTPUT_NAME "railcore"
)
