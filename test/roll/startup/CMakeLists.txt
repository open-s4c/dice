find_package(Threads REQUIRED)

add_library(roll-startup-dependency SHARED dependency.c)
target_link_libraries(roll-startup-dependency PRIVATE Threads::Threads)

add_library(roll-startup-runtime SHARED runtime.c)
add_dice_core(roll-startup-runtime "${CMAKE_CURRENT_SOURCE_DIR}/runtime.dice")
add_dice_mods(roll-startup-runtime self pthread_mutex)
# The startup_trigger reference ensures a DT_NEEDED dependency even with
# --as-needed. Its constructor runs before the runtime's constructors.
target_link_libraries(roll-startup-runtime PRIVATE roll-startup-dependency)

add_executable(roll-startup-test main.c)
target_link_libraries(roll-startup-test PRIVATE roll-startup-runtime)

add_test(NAME roll-startup COMMAND ${CMAKE_COMMAND} -E env
         --unset=DICE_PLUGIN_MODULES
         "LD_PRELOAD=$<TARGET_FILE:roll-startup-runtime>"
         "DICE_EXCLUDE_DSO=123"
         $<TARGET_FILE:roll-startup-test>)
set_tests_properties(roll-startup PROPERTIES TIMEOUT 30)
