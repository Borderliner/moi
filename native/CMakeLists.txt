cmake_minimum_required(VERSION 3.22)
project(moi LANGUAGES C)
set(CMAKE_C_STANDARD 11)
find_package(SDL3 REQUIRED CONFIG)
option(MOI_PRODUCTION "Build a project for distribution" OFF)

if(ANDROID)
    if(ANDROID_ABI STREQUAL "arm64-v8a")
        set(machine tarm64le)
        set(cpu AARCH64)
        set(arch_src clearcache.c)
    elseif(ANDROID_ABI STREQUAL "x86_64")
        set(machine ta6le)
        set(cpu X86_64)
        set(arch_src i3le.c)
    else()
        message(FATAL_ERROR "No Chez target for ${ANDROID_ABI}")
    endif()
    # Mirror the kernel sources in Chez 10.4.1 c/build.zuo. Use the NDK's
    # zlib and the LZ4 sources distributed with this same Chez release.
    set(kernel_src
        statics.c segment.c alloc.c symbol.c intern.c gcwrapper.c
        gc-011.c gc-par.c gc-ocd.c gc-oce.c number.c schsig.c io.c
        new-io.c print.c fasl.c vfasl.c stats.c foreign.c prim.c prim5.c
        flushcache.c schlib.c thread.c expeditor.c scheme.c compress-io.c
        random.c ffi.c self-exe.c ${arch_src})
    list(TRANSFORM kernel_src PREPEND "${CHEZ_ROOT}/c/")
    include(platform/android/chez-thread.cmake)
    include(platform/android/chez-fasl.cmake)
    set(lz4 "${CHEZ_ROOT}/lz4/lib")
    add_library(chez STATIC ${kernel_src}
        ${lz4}/lz4.c ${lz4}/lz4frame.c ${lz4}/lz4hc.c ${lz4}/xxhash.c)
    target_compile_definitions(chez PRIVATE ${cpu} _GNU_SOURCE WRITE_XOR_EXECUTE_CODE)
    target_include_directories(chez PUBLIC "${CHEZ_ROOT}/boot/${machine}"
        PRIVATE "${CHEZ_ROOT}/c" "${lz4}" platform/android)
    target_link_libraries(chez PUBLIC z m dl)
    add_library(main SHARED platform/android/services.c platform/android/text.c platform/android/access.c)
    # Keep both the development and distribution kernels optimized for size.
    foreach(target IN ITEMS chez main)
        target_compile_options(${target} PRIVATE -Os)
    endforeach()
    target_link_options(main PRIVATE "-Wl,-z,max-page-size=16384")
    target_link_libraries(main PRIVATE log)
elseif(WIN32)
    set(host "${CHEZ_ROOT}/ta6nt")
    add_library(chez SHARED IMPORTED)
    set_target_properties(chez PROPERTIES
        IMPORTED_IMPLIB "${host}/bin/ta6nt/csv1041.lib"
        IMPORTED_LOCATION "${host}/bin/ta6nt/csv1041.dll"
        INTERFACE_INCLUDE_DIRECTORIES "${host}/boot/ta6nt")
    enable_language(RC)
    enable_language(CXX)
    add_executable(main platform/windows/services.c platform/windows/integration.c platform/windows/text.cpp platform/windows/access.cpp platform/windows/moi.rc)
    target_link_libraries(main PRIVATE d2d1 dwrite windowscodecs ole32 oleacc oleaut32 comctl32 shell32)
    get_filename_component(resources "${CMAKE_CURRENT_BINARY_DIR}/../resources" ABSOLUTE)
    target_include_directories(main PRIVATE "${resources}")
    set_property(SOURCE platform/windows/moi.rc PROPERTY OBJECT_DEPENDS "${resources}/moi.ico")
    target_compile_definitions(main PRIVATE SCHEME_IMPORT)
    set_target_properties(main PROPERTIES OUTPUT_NAME moi MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    if(MOI_PRODUCTION)
        set_target_properties(main PROPERTIES WIN32_EXECUTABLE ON)
        target_compile_options(main PRIVATE $<$<COMPILE_LANGUAGE:C,CXX>:/Zi>)
        target_link_options(main PRIVATE /DEBUG:FULL /OPT:REF /OPT:ICF /PDBALTPATH:%_PDB%)
    endif()
    foreach(dep IN ITEMS chez SDL3::SDL3)
        add_custom_command(TARGET main POST_BUILD COMMAND ${CMAKE_COMMAND} -E
            copy_if_different $<TARGET_FILE:${dep}> $<TARGET_FILE_DIR:main>)
    endforeach()
elseif(CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    enable_language(OBJC)
    set(boot "${CHEZ_ROOT}/${MOI_CHEZ_MACHINE}/boot/${MOI_CHEZ_MACHINE}")
    add_library(chez STATIC IMPORTED)
    set_target_properties(chez PROPERTIES IMPORTED_LOCATION "${boot}/libkernel.a"
        INTERFACE_INCLUDE_DIRECTORIES "${boot}")
    set(host "${CHEZ_ROOT}/${MOI_CHEZ_MACHINE}")
    add_executable(main platform/macos/services.m platform/macos/text.m platform/macos/access.m)
    target_compile_definitions(main PRIVATE MOI_MACOS)
    target_include_directories(main PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/../resources")
    target_compile_options(main PRIVATE "$<$<COMPILE_LANGUAGE:OBJC>:-fobjc-arc>")
    set_target_properties(main PROPERTIES OUTPUT_NAME moi ENABLE_EXPORTS ON)
    target_link_libraries(chez INTERFACE "${host}/zlib/libz.a" "${host}/lz4/lib/liblz4.a" iconv)
    target_link_libraries(main PRIVATE "-framework UserNotifications" "-framework Cocoa" "-framework CoreText"
        "-framework CoreGraphics")
elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(DESKTOP REQUIRED IMPORTED_TARGET pangocairo pangoft2 fontconfig gio-2.0 atk atk-bridge-2.0)
    set(boot "${CHEZ_ROOT}/ta6le/boot/ta6le")
    add_library(chez STATIC IMPORTED)
    set_target_properties(chez PROPERTIES IMPORTED_LOCATION "${boot}/libkernel.a"
        INTERFACE_INCLUDE_DIRECTORIES "${boot}")
    add_executable(main platform/linux/services.c platform/linux/integration.c platform/linux/text.c platform/linux/access.c)
    target_compile_definitions(main PRIVATE MOI_LINUX)
    target_include_directories(main PRIVATE "${CMAKE_CURRENT_BINARY_DIR}/../resources")
    set_target_properties(main PROPERTIES OUTPUT_NAME moi ENABLE_EXPORTS ON)
    target_link_libraries(main PRIVATE chez PkgConfig::DESKTOP z lz4 m dl pthread rt)
    if(MOI_PRODUCTION)
        target_link_options(main PRIVATE -Wl,--strip-debug)
    endif()
else()
    message(FATAL_ERROR "Supported targets are Android, Windows x64, Linux x64 and macOS")
endif()
target_link_libraries(main PRIVATE SDL3::SDL3 chez)
# Every platform provides services, text shaping and accessibility. Compile
# the same runtime and drawing code for all four backends.
target_include_directories(main PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_sources(main PRIVATE
    runtime/main.c runtime/modules.c runtime/windows.c runtime/documents.c platform/platform.c input/ui.c input/peripherals.c input/clipboard.c
    rendering/canvas.c rendering/geometry.c rendering/media.c rendering/gradient.c rendering/effects.c)
include(modules/build.cmake)

# Only the SDK sources need the native tree on their include path. Package
# sources added below use the public headers and their own dependencies.
get_target_property(host_sources main SOURCES)
set_property(SOURCE ${host_sources} APPEND PROPERTY INCLUDE_DIRECTORIES "${CMAKE_CURRENT_SOURCE_DIR}")
if(MOI_PLUGIN_DIR)
    include(plugins/build.cmake)
endif()

set(MOI_RENDERER "default" CACHE STRING "Preferred SDL renderer")
if(NOT MOI_RENDERER MATCHES "^(default|gpu|software)$")
    message(FATAL_ERROR "Invalid MOI_RENDERER")
endif()
target_compile_definitions(main PRIVATE MOI_RENDERER="${MOI_RENDERER}")
include(rendering/shaders/build.cmake)
option(MOI_RENDER_BENCHMARK "Compile the Daybreak test probe" OFF)
if(MOI_RENDER_BENCHMARK)
    target_compile_definitions(main PRIVATE MOI_RENDER_BENCHMARK)
    if(WIN32)
        target_link_libraries(main PRIVATE psapi)
    endif()
endif()

option(MOI_DEVELOPMENT "Link development host metrics" OFF)
if(MOI_DEVELOPMENT)
    target_compile_definitions(main PRIVATE MOI_DEVELOPMENT)
    if(WIN32)
        target_link_libraries(main PRIVATE psapi)
    endif()
endif()
