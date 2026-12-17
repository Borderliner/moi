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
include("${adapter}/chez-thread.cmake")
include("${adapter}/chez-fasl.cmake")
set(lz4 "${CHEZ_ROOT}/lz4/lib")
add_library(chez STATIC ${kernel_src}
    ${lz4}/lz4.c ${lz4}/lz4frame.c ${lz4}/lz4hc.c ${lz4}/xxhash.c)
target_compile_definitions(chez PRIVATE ${cpu} _GNU_SOURCE WRITE_XOR_EXECUTE_CODE)
target_include_directories(chez PUBLIC "${CHEZ_ROOT}/boot/${machine}"
    PRIVATE "${CHEZ_ROOT}/c" "${lz4}" "${adapter}")
target_link_libraries(chez PUBLIC z m dl)
add_library(main SHARED "${adapter}/callbacks.c" "${adapter}/services.c" "${adapter}/text.c" "${adapter}/access.c")
if(MOI_EMBEDDED_VIEWS)
    target_compile_definitions(main PRIVATE MOI_EMBEDDED_VIEWS)
    target_sources(main PRIVATE "${adapter}/views.c")
endif()
# Keep both the development and distribution kernels optimized for size.
foreach(target IN ITEMS chez main)
    target_compile_options(${target} PRIVATE -Os)
endforeach()
target_link_options(main PRIVATE "-Wl,-z,max-page-size=16384")
target_link_libraries(main PRIVATE log)
