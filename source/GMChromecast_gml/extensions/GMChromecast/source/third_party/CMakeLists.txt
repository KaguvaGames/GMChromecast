cmake_minimum_required(VERSION 3.18)
# Nothing to build. third_party/arcore (git-ignored) is filled by tools/android/fetch_arcore.py: Google's C header and
# the libraries the Android build links against (see src/CMakeLists.txt).
add_library(ext_third_party INTERFACE)
set(_EXT_TP_RUNTIME_DLLS "" PARENT_SCOPE)
