set(SRC_DIR ${CMAKE_CURRENT_LIST_DIR})

# =============================================================================
# GameMaker iOS integration (optional)
# =============================================================================
set(EXT_GM_XCODEPROJ_OVERRIDE "/ABS/PATH/TO/GAME.xcodeproj" CACHE STRING "" FORCE)
set(EXT_GM_APP_TARGET_OVERRIDE "" CACHE STRING "" FORCE)

# =============================================================================
# Public headers for Apple XCFramework packaging
# =============================================================================
set(EXT_PUBLIC_HEADERS_IOS
    "${CMAKE_SOURCE_DIR}/src/ios/${PROJECT_NAME}_ios.h;${CMAKE_SOURCE_DIR}/code_gen/ios/${PROJECT_NAME}Internal_ios.h"
    CACHE STRING "Semicolon-separated list of public headers to embed in the iOS xcframework")

# =============================================================================
# Sources
#   src/native   Windows, macOS, Linux: the simulated TV's page server
#   src/ios      Google's Cast SDK for iOS
#   (Android is Java: AndroidSource/Java/GMChromecast.java. HTML5: GMChromecast.js)
# =============================================================================
if(APPLE AND (CMAKE_OSX_SYSROOT MATCHES "iphone"))
  file(GLOB TARGET_SRCS CONFIGURE_DEPENDS "${SRC_DIR}/ios/*.mm")
  # Google's SDK is not in this repository: tools/mac/fetch_cast_ios.sh downloads it. Only its headers are used here,
  # the game's Xcode project links it (the pod in GMChromecast.yy).
  set(CAST_DIR "${CMAKE_SOURCE_DIR}/third_party/cast_ios/GoogleCast.xcframework")
  if(CMAKE_OSX_SYSROOT MATCHES "simulator")
    set(_CAST_SLICE "${CAST_DIR}/ios-arm64_x86_64-simulator")
  else()
    set(_CAST_SLICE "${CAST_DIR}/ios-arm64")
  endif()
  if(NOT EXISTS "${CAST_DIR}/Info.plist")
    message(FATAL_ERROR "Google's Cast SDK is missing: run  bash tools/mac/fetch_cast_ios.sh")
  endif()
  target_compile_options(${PROJECT_NAME} PRIVATE "-iframework${_CAST_SLICE}")
else()
  file(GLOB TARGET_SRCS CONFIGURE_DEPENDS "${SRC_DIR}/native/*.cpp")
  if(WIN32)
    target_link_libraries(${PROJECT_NAME} PRIVATE ws2_32)
  elseif(NOT APPLE)
    find_package(Threads REQUIRED)
    target_link_libraries(${PROJECT_NAME} PRIVATE Threads::Threads)
  endif()
endif()

target_sources(${PROJECT_NAME} PRIVATE ${TARGET_SRCS})
target_include_directories(${PROJECT_NAME} PRIVATE "${SRC_DIR}" "${SRC_DIR}/native")
