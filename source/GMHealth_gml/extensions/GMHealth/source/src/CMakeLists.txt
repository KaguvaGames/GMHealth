set(SRC_DIR ${CMAKE_CURRENT_LIST_DIR})

# =============================================================================
# GameMaker iOS integration (optional)
# =============================================================================
set(EXT_GM_XCODEPROJ_OVERRIDE "/ABS/PATH/TO/GAME.xcodeproj" CACHE STRING "" FORCE)
set(EXT_GM_APP_TARGET_OVERRIDE "" CACHE STRING "" FORCE)

# =============================================================================
# Public headers for the iOS xcframework
# =============================================================================
set(EXT_PUBLIC_HEADERS_IOS
    "${CMAKE_SOURCE_DIR}/src/ios/${PROJECT_NAME}_ios.h;${CMAKE_SOURCE_DIR}/code_gen/ios/${PROJECT_NAME}Internal_ios.h"
    CACHE STRING "Semicolon-separated list of public headers to embed in the iOS xcframework")

# =============================================================================
# Sources: iOS only. Android is Kotlin (AndroidSource/Java/GMHealthKotlin.kt), every other platform is GML.
# =============================================================================
if(NOT (APPLE AND CMAKE_OSX_SYSROOT MATCHES "iphone"))
  message(FATAL_ERROR "GMHealth's native library is built for iOS only")
endif()
file(GLOB TARGET_SRCS CONFIGURE_DEPENDS "${SRC_DIR}/ios/*.mm")
set_source_files_properties(${TARGET_SRCS} PROPERTIES COMPILE_FLAGS "-fobjc-arc")
target_sources(${PROJECT_NAME} PRIVATE ${TARGET_SRCS})
target_include_directories(${PROJECT_NAME} PRIVATE "${SRC_DIR}")
# No user paths in the library. The game's Xcode project links the frameworks (iosSystemFrameworkEntries in the .yy).
target_compile_options(${PROJECT_NAME} PRIVATE "-ffile-prefix-map=${CMAKE_SOURCE_DIR}=.")
