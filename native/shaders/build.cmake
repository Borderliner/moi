# Generate source headers in the target build tree. No shader compiler is
# needed on the device. Missing compilers select the cached CPU filter.
if(ANDROID)
    if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Darwin")
        set(shader_host darwin-x86_64)
    elseif(CMAKE_HOST_SYSTEM_NAME STREQUAL "Windows")
        set(shader_host windows-x86_64)
    else()
        set(shader_host linux-x86_64)
    endif()
    find_program(GLSLC glslc HINTS "${CMAKE_ANDROID_NDK}/shader-tools/${shader_host}" NO_CMAKE_FIND_ROOT_PATH)
else()
    find_program(GLSLC glslc HINTS "$ENV{ANDROID_HOME}/ndk/28.2.13676358/shader-tools/windows-x86_64")
    find_program(DXC dxc HINTS "$ENV{WindowsSdkVerBinPath}/x64")
endif()

function(moi_shader format input compiler)
    set(out "${CMAKE_CURRENT_BINARY_DIR}/image.${format}")
    add_custom_command(OUTPUT "${out}.h"
        COMMAND "${compiler}" ${ARGN} "${out}" "${CMAKE_CURRENT_SOURCE_DIR}/shaders/${input}"
        COMMAND "${CMAKE_COMMAND}" "-DINPUT=${out}" "-DFORMAT=${format}" -P "${CMAKE_CURRENT_SOURCE_DIR}/shaders/embed.cmake"
        DEPENDS "shaders/${input}" shaders/embed.cmake
        VERBATIM)
    target_sources(main PRIVATE "${out}.h")
    target_compile_definitions(main PRIVATE "MOI_HAS_${format}")
endfunction()

target_include_directories(main PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
if(GLSLC)
    moi_shader(spv image.frag "${GLSLC}" -O -o)
endif()
if(DXC)
    moi_shader(dxil image.hlsl "${DXC}" -T ps_6_0 -E main -Qstrip_debug -Qstrip_reflect -Fo)
endif()
