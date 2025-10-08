# Application-level CMakeLists.txt for ozvault
#
# This file controls the build of the application itself as well as which
# plugins are built. If you add a new plugin, add it to the list below.

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "ozvault")

# Define the application target. To change its name, change BINARY_NAME above,
# not the value here, or `flutter run` will no longer work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "flutter_window.cpp"
  "flutter_window.h"
  "main.cpp"
  "utils.cpp"
  "utils.h"
  "win32_window.cpp"
  "win32_window.h"
  "runner.exe.manifest"
  "Runner.rc"
  "resource.h"
)

# Apply a standard set of build settings to this target. This can be removed
# for targets that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
run_flutter_assemble(${BINARY_NAME} "windows" "windows_")

# Only the install-generated bundle's copy of the executable will run
# correctly.
set_target_properties(${BINARY_NAME} PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${FLUTTER_ASSET_DIR_NAME}"
)