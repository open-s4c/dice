# Copyright (C) 2026 Huawei Technologies Co., Ltd.
# SPDX-License-Identifier: 0BSD

include_guard(GLOBAL)

# Generate and run the interposition tests for one module.
#
# With CONFIG, build an isolated Roll runtime and link the test to it.
# Without CONFIG, exercise Dice's traditional preload module, as before.
# HEADER is a list of C include tokens (e.g. "<dice/events/malloc.h>").
# MAPPINGS extends the built-in tmplr signature mappings.
function(dice_add_interpose_test MODULE)
  cmake_parse_arguments(
    TEST
    ""
    "CONFIG"
    "HEADER;FUNCTIONS;IMPORT_PATHS;MAPPINGS;INCLUDE_DIRECTORIES;LINK_LIBRARIES;COMPILE_OPTIONS;PRELOAD_TARGETS"
    ${ARGN})

  if(TEST_UNPARSED_ARGUMENTS OR TEST_KEYWORDS_MISSING_VALUES OR NOT TEST_HEADER
     OR NOT TEST_FUNCTIONS)
    message(FATAL_ERROR
            "dice_add_interpose_test(${MODULE}): HEADER and FUNCTIONS are required; invalid arguments: ${TEST_UNPARSED_ARGUMENTS} ${TEST_KEYWORDS_MISSING_VALUES}")
  endif()

  if(TEST_CONFIG)
    if(TEST_PRELOAD_TARGETS)
      message(FATAL_ERROR "Roll interpose tests do not use PRELOAD_TARGETS")
    endif()
    set(target roll_${MODULE}_test)
    set(test_name roll-interpose-${MODULE})
    set(expand_target expand-roll-test-${MODULE})
  else()
    if(TEST_IMPORT_PATHS)
      message(FATAL_ERROR "IMPORT_PATHS requires CONFIG")
    endif()
    set(target ${MODULE}_test)
    set(test_name interpose-${target})
    set(expand_target expand-test-${MODULE})
  endif()

  get_filename_component(test_root
    "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/../test" ABSOLUTE)
  set(templates "${test_root}/interpose")
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/${target}.c")
  set(mappings "${templates}/interposed_.h.in" ${TEST_MAPPINGS})
  set(headers)
  foreach(header IN LISTS TEST_HEADER)
    list(APPEND headers "'${header}'")
  endforeach()
  string(REPLACE ";" "\\;" escaped_headers "${headers}")
  string(REPLACE ";" "\\;" escaped_functions "${TEST_FUNCTIONS}")

  add_custom_command(
    OUTPUT "${generated}"
    COMMAND $<TARGET_FILE:tmplr>
      -l 2048
      "-DINCL=${escaped_headers}"
      "-DFOO=${escaped_functions}"
      ${mappings}
      "${templates}/interpose_test.c.in"
      > "${target}_.c.tmp"
    COMMAND ${CMAKE_COMMAND} -E rename "${target}_.c.tmp" "${target}_.c"
    COMMAND $<TARGET_FILE:tmplr>
      -l 2048
      -sP\\$$_
      "-DFOO=${escaped_functions}"
      "${templates}/interposed__.h.in"
      "${target}_.c"
      > "${target}.c.tmp"
    COMMAND ${CMAKE_COMMAND} -E rename "${target}.c.tmp" "${target}.c"
    WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}"
    DEPENDS tmplr
      "${templates}/interpose_test.c.in"
      "${templates}/interposed_.h.in"
      "${templates}/interposed__.h.in"
      ${TEST_MAPPINGS})

  add_custom_target(${expand_target} DEPENDS "${generated}")
  add_dependencies(expand-tests ${expand_target})
  set_source_files_properties("${generated}" PROPERTIES GENERATED TRUE)
  add_executable(${target} "${generated}")
  add_dependencies(${target} ${expand_target})
  target_include_directories(${target} PRIVATE
    "${test_root}/include" ${TEST_INCLUDE_DIRECTORIES})
  target_compile_definitions(${target} PRIVATE VATOMIC_BUILTINS)
  target_compile_options(${target} PRIVATE
    -fno-builtin-memcpy -fno-builtin-memset -fno-builtin-memmove
    ${TEST_COMPILE_OPTIONS})
  target_link_libraries(${target} PRIVATE tsano ${TEST_LINK_LIBRARIES})

  if(TEST_CONFIG)
    # Both the test and its sole interposition module must consume the
    # same generated interface. The test's callbacks register dynamically.
    set(runtime roll-interpose-${MODULE}-runtime)
    add_library(${runtime} SHARED)
    set(imports)
    if(TEST_IMPORT_PATHS)
      list(APPEND imports IMPORT_PATHS ${TEST_IMPORT_PATHS})
    endif()
    add_dice_core(${runtime} "${TEST_CONFIG}" ${imports})
    add_dice_mods(${runtime} ${MODULE})
    get_target_property(header ${runtime} DICE_ROLL_HEADER)
    add_dependencies(${target} ${runtime}-dice-generate)
    target_compile_options(${target} PRIVATE "-include" "${header}")
    target_link_libraries(${target} PRIVATE
      ${runtime}-dice.h ${runtime} Threads::Threads)

    # A directly linked Roll runtime must not be mixed with legacy preload
    # libraries (or loaded into the shell running the legacy Dice script).
    add_test(NAME ${test_name} COMMAND "$<TARGET_FILE:${target}>")
    set_tests_properties(${test_name} PROPERTIES TIMEOUT 20)
    if(NOT TARGET dice-roll-interpose-tests)
      add_custom_target(dice-roll-interpose-tests)
    endif()
    add_dependencies(dice-roll-interpose-tests ${target})
  else()
    target_link_libraries(${target} PRIVATE dice.h dice pthread)
    if(NOT TEST_PRELOAD_TARGETS)
      set(TEST_PRELOAD_TARGETS dice-${MODULE})
    endif()
    set(preload)
    foreach(module IN LISTS TEST_PRELOAD_TARGETS)
      list(APPEND preload "$<TARGET_FILE:${module}>")
    endforeach()
    list(JOIN preload ":" preload)
    add_test(NAME ${test_name}
             COMMAND ${DICE_SCRIPT} -preload "${preload}"
                     "$<TARGET_FILE:${target}>")
  endif()

  if(ENABLE_SANITIZER)
    target_compile_options(${target} PRIVATE ${LIBSAN_C_FLAGS})
    target_link_options(${target} PRIVATE ${LIBSAN_LD_FLAGS})
    target_link_libraries(${target} PRIVATE ${LIBSAN_LINK})
  endif()
endfunction()
