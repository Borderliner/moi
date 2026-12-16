enable_language(OBJC)
set(boot "${CHEZ_ROOT}/${MOI_CHEZ_MACHINE}/boot/${MOI_CHEZ_MACHINE}")
add_library(chez STATIC IMPORTED)
set_target_properties(chez PROPERTIES IMPORTED_LOCATION "${boot}/libkernel.a"
    INTERFACE_INCLUDE_DIRECTORIES "${boot}")
set(host "${CHEZ_ROOT}/${MOI_CHEZ_MACHINE}")
add_executable(main "${adapter}/services.m" "${adapter}/text.m" "${adapter}/access.m")
target_compile_definitions(main PRIVATE MOI_MACOS)
target_include_directories(main PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/../resources")
target_compile_options(main PRIVATE "$<$<COMPILE_LANGUAGE:OBJC>:-fobjc-arc>")
set_target_properties(main PROPERTIES OUTPUT_NAME moi ENABLE_EXPORTS ON)
target_link_libraries(chez INTERFACE "${host}/zlib/libz.a" "${host}/lz4/lib/liblz4.a" iconv)
target_link_libraries(main PRIVATE "-framework UserNotifications" "-framework Cocoa" "-framework CoreText"
    "-framework CoreGraphics")
