# Runner-level CMakeLists for ozvault (Windows)

set(BINARY_NAME "ozvault")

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
  "../flutter/generated_plugin_registrant.cc"
)

# Apply standard settings supplied by Flutter
apply_standard_settings(${BINARY_NAME})

# Set Windows subsystem
set_target_properties(${BINARY_NAME} PROPERTIES
  WIN32_EXECUTABLE TRUE
)

# Link Flutter libs and Windows APIs
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app dwmapi)

# Include this dir so headers resolve
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Put the built exe next to Flutter assets bundle
set_target_properties(${BINARY_NAME} PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${FLUTTER_ASSET_DIR_NAME}"
)

# Copy Flutter DLLs/plugins after build (Flutter macro writes the right vars)
add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
    "$<TARGET_FILE:flutter_wrapper_plugin>"
    "$<TARGET_FILE_DIR:${BINARY_NAME}>"
)

# DO NOT call run_flutter_assemble() here. It's driven by the top-level
# Flutter-managed CMake added via add_subdirectory(flutter).
