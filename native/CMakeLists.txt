cmake_minimum_required(VERSION 3.22)
project(moi LANGUAGES C)
set(CMAKE_C_STANDARD 11)
find_package(SDL3 REQUIRED CONFIG)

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
    set(lz4 "${CHEZ_ROOT}/lz4/lib")
    add_library(chez STATIC ${kernel_src}
        ${lz4}/lz4.c ${lz4}/lz4frame.c ${lz4}/lz4hc.c ${lz4}/xxhash.c)
    target_compile_definitions(chez PRIVATE ${cpu} _GNU_SOURCE WRITE_XOR_EXECUTE_CODE)
    target_include_directories(chez PUBLIC "${CHEZ_ROOT}/boot/${machine}"
        PRIVATE "${CHEZ_ROOT}/c" "${lz4}" android)
    target_link_libraries(chez PUBLIC z m dl)
    add_library(main SHARED main.c canvas.c geometry.c media.c ui.c platform.c android/services.c android/text.c android/access.c)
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
    add_executable(main main.c canvas.c geometry.c media.c ui.c platform.c windows/services.c windows/text.cpp windows/access.cpp moi.rc)
    target_link_libraries(main PRIVATE d2d1 dwrite windowscodecs ole32 oleacc oleaut32 comctl32)
    get_filename_component(resources "${CMAKE_CURRENT_BINARY_DIR}/../resources" ABSOLUTE)
    target_include_directories(main PRIVATE "${resources}")
    set_property(SOURCE moi.rc PROPERTY OBJECT_DEPENDS "${resources}/moi.ico")
    target_compile_definitions(main PRIVATE SCHEME_IMPORT)
    set_target_properties(main PROPERTIES OUTPUT_NAME moi MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    foreach(dep IN ITEMS chez SDL3::SDL3)
        add_custom_command(TARGET main POST_BUILD COMMAND ${CMAKE_COMMAND} -E
            copy_if_different $<TARGET_FILE:${dep}> $<TARGET_FILE_DIR:main>)
    endforeach()
else()
    message(FATAL_ERROR "This prototype currently builds for Android and Windows x64")
endif()
target_link_libraries(main PRIVATE SDL3::SDL3 chez)
set(MOI_RENDERER "default" CACHE STRING "Preferred SDL renderer")
if(NOT MOI_RENDERER MATCHES "^(default|gpu|software)$")
    message(FATAL_ERROR "Invalid MOI_RENDERER")
endif()
target_compile_definitions(main PRIVATE MOI_RENDERER="${MOI_RENDERER}")
include(shaders/build.cmake)
option(MOI_RENDER_BENCHMARK "Compile the Daybreak test probe" OFF)
if(MOI_RENDER_BENCHMARK)
    target_compile_definitions(main PRIVATE MOI_RENDER_BENCHMARK)
    if(WIN32)
        target_link_libraries(main PRIVATE psapi)
    endif()
endif()
