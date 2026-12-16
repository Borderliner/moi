# Chez 10.4.1 brackets thread teardown with a write window over *all*
# code generations. On Android mprotect is process-wide. Other threads
# are still executing, unlike during a stop-the-world collection.
# Only close_off_segment's forward marker needs a write to space_code.
# Use Chez's existing segment hint for that one word. Leave the SDK intact.
set(thread_source "${CHEZ_ROOT}/c/thread.c")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${thread_source}")
file(READ "${thread_source}" thread)
string(REPLACE "\r\n" "\n" thread "${thread}")
set(original [=[      S_thread_start_code_write(tc, static_generation, 0, NULL, 0);
      {
        ISPC s; IGEN g;
        thread_gc *tgc = THREAD_GC(tc);
        for (g = 0; g <= static_generation; g++)
          for (s = 0; s <= max_real_space; s++)
            if (tgc->next_loc[g][s])
              S_close_off_thread_local_segment(tc, s, g);
      }
      S_thread_end_code_write(tc, static_generation, 0, NULL, 0);]=])
set(replacement [=[      /* moi Android change: restrict the write window to the end marker. */
      {
        ISPC s; IGEN g;
        thread_gc *tgc = THREAD_GC(tc);
        for (g = 0; g <= static_generation; g++)
          for (s = 0; s <= max_real_space; s++)
            if (tgc->next_loc[g][s]) {
              void *end = TO_VOIDP(tgc->next_loc[g][s]);
              if (s == space_code) S_thread_start_code_write(tc, 0, 0, end, sizeof(ptr));
              S_close_off_thread_local_segment(tc, s, g);
              if (s == space_code) S_thread_end_code_write(tc, 0, 0, end, sizeof(ptr));
            }
      }]=])
string(FIND "${thread}" "${original}" found)
if(found EQUAL -1)
    message(FATAL_ERROR "Unexpected Chez thread teardown. Check the pinned 10.4.1 SDK.")
endif()
string(REPLACE "${original}" "${replacement}" patched "${thread}")
set(patched_thread "${CMAKE_CURRENT_BINARY_DIR}/moi-thread.c")
file(GENERATE OUTPUT "${patched_thread}" CONTENT "${patched}")
list(REMOVE_ITEM kernel_src "${thread_source}")
list(APPEND kernel_src "${patched_thread}")
