cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Win32 fixed-version components are 16-bit. Store major, YY, MMDD and NN
# separately, and retain the tag as the human-readable product version.
string(REGEX REPLACE "^0+" "" RE_PATCH "${FLUTTER_VERSION_PATCH}")
if(RE_PATCH STREQUAL "")
  set(RE_PATCH 0)
endif()
math(EXPR RE_MONTH_DAY "${RE_PATCH} / 100")
math(EXPR RE_SEQUENCE "${RE_PATCH} % 100")
set(RE_PADDED_PATCH "000000${RE_PATCH}")
string(LENGTH "${RE_PADDED_PATCH}" RE_PATCH_LENGTH)
math(EXPR RE_PATCH_START "${RE_PATCH_LENGTH} - 6")
string(SUBSTRING "${RE_PADDED_PATCH}" ${RE_PATCH_START} 6 RE_DISPLAY_PATCH)
set(RE_DISPLAY_YEAR "0${FLUTTER_VERSION_MINOR}")
string(LENGTH "${RE_DISPLAY_YEAR}" RE_YEAR_LENGTH)
math(EXPR RE_YEAR_START "${RE_YEAR_LENGTH} - 2")
string(SUBSTRING "${RE_DISPLAY_YEAR}" ${RE_YEAR_START} 2 RE_DISPLAY_YEAR)
target_compile_definitions(${BINARY_NAME} PRIVATE
  "READING_RE_VERSION=\"${FLUTTER_VERSION_MAJOR}.${RE_DISPLAY_YEAR}.${RE_DISPLAY_PATCH}\""
  "READING_RE_VERSION_FIXED=${FLUTTER_VERSION_MAJOR},${FLUTTER_VERSION_MINOR},${RE_MONTH_DAY},${RE_SEQUENCE}"
)

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
