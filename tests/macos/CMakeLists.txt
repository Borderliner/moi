cmake_minimum_required(VERSION 3.22)
project(moi_macos_checks LANGUAGES C OBJC)
find_package(SDL3 REQUIRED CONFIG)
set(native "${CMAKE_CURRENT_SOURCE_DIR}/../../native")
set(adapter "${CMAKE_CURRENT_SOURCE_DIR}/../../platforms/macos/native")
add_executable(controls controls.m input.c "${adapter}/access.m" "${adapter}/text.m" "${adapter}/services.m")
target_compile_definitions(controls PRIVATE MOI_MACOS)
target_compile_options(controls PRIVATE -UNDEBUG "$<$<COMPILE_LANGUAGE:OBJC>:-fobjc-arc>")
target_include_directories(controls PRIVATE "${native}" "${HOST}/boot/${MACHINE}")
target_link_libraries(controls PRIVATE SDL3::SDL3 "${HOST}/boot/${MACHINE}/libkernel.a"
    "${HOST}/zlib/libz.a" "${HOST}/lz4/lib/liblz4.a" iconv
    "-framework UserNotifications" "-framework Cocoa" "-framework CoreText" "-framework CoreGraphics")
