# Chez 10.4.1 selects a static-generation code write window for every
# boot entry, including ordinary FASL. Only VFASL loads directly into
# static space. Use the normal FASL loader's current allocation segments
# for ordinary entries. Keep both W^X transitions and the cache flush.
set(fasl_source "${CHEZ_ROOT}/c/fasl.c")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${fasl_source}")
file(READ "${fasl_source}" fasl)
# Restrict the substitution to fasl_entry. Leave S_bv_fasl_read's
# separate bytevector path unchanged.
string(FIND "${fasl}" "      kind = S_fasl_bytein(f); /* fasl or vfasl */" entry)
if(entry EQUAL -1)
    message(FATAL_ERROR "Unexpected Chez FASL entry. Check the pinned 10.4.1 SDK.")
endif()
foreach(edge IN ITEMS start end)
    set(call "      S_thread_${edge}_code_write(tc, S_vfasl_boot_mode ? static_generation : 0, 1, NULL, 0);")
    string(FIND "${fasl}" "${call}" pos)
    if(pos LESS entry)
        message(FATAL_ERROR "Unexpected Chez FASL loader. Check the pinned 10.4.1 SDK.")
    endif()
    string(REPLACE "S_vfasl_boot_mode ?" "(kind == fasl_type_vfasl && S_vfasl_boot_mode) ?" replacement "${call}")
    string(REPLACE "${call}" "${replacement}" fasl "${fasl}")
endforeach()
set(patched_fasl "${CMAKE_CURRENT_BINARY_DIR}/moi-fasl.c")
file(GENERATE OUTPUT "${patched_fasl}" CONTENT "${fasl}")
list(REMOVE_ITEM kernel_src "${fasl_source}")
list(APPEND kernel_src "${patched_fasl}")
