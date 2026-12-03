include_guard(GLOBAL)

# Source properties are shared within a CMake directory. Resolve the header from
# the compiling target, so two libraries can compile the same source with
# different configurations without affecting an unconfigured target.
function(_dice_source target path slot runtime)
  get_source_file_property(configured "${path}" TARGET_DIRECTORY
                           ${target} DICE_ROLL_CONFIGURED)
  if(NOT configured)
    set(rolled "$<BOOL:$<TARGET_PROPERTY:DICE_ROLL_HEADER>>")
    # Only C/C++ sources can consume the generated C header. Keep the
    # module-specific compile options for assembly sources as well.
    set(rolled_c "$<AND:${rolled},$<COMPILE_LANGUAGE:C,CXX>>")
    set_property(
      SOURCE "${path}" TARGET_DIRECTORY ${target}
      APPEND
      PROPERTY
        COMPILE_OPTIONS
        "$<${rolled_c}:-include;$<TARGET_PROPERTY:DICE_ROLL_HEADER>>"
        "$<${rolled}:${ARGN}>")
    set(definitions "DICE_MODULE_SLOT=${slot}")
    if(runtime)
      list(APPEND definitions DICE_ROLL_RUNTIME)
    endif()
    set_property(
      SOURCE "${path}" TARGET_DIRECTORY ${target}
      APPEND
      PROPERTY COMPILE_DEFINITIONS "$<${rolled_c}:${definitions}>")
    set_property(SOURCE "${path}" TARGET_DIRECTORY ${target}
                 PROPERTY DICE_ROLL_CONFIGURED TRUE)
  endif()
  target_sources(${target} PRIVATE "${path}")
endfunction()

function(add_dice_core target config)
  cmake_parse_arguments(PARSE_ARGV 2 CORE "CHECK_ROUTES" "" "IMPORT_PATHS;IMPORTS")
  if(CORE_UNPARSED_ARGUMENTS OR CORE_KEYWORDS_MISSING_VALUES OR NOT config)
    message(
      FATAL_ERROR
        "Usage: add_dice_core(target config.dice [CHECK_ROUTES] [IMPORT_PATHS directory ...] [IMPORTS library ...])")
  endif()
  if(NOT TARGET "${target}")
    message(FATAL_ERROR "add_dice_core: target '${target}' does not exist")
  endif()
  get_target_property(kind "${target}" TYPE)
  get_target_property(imported "${target}" IMPORTED)
  get_target_property(alias "${target}" ALIASED_TARGET)
  if(imported
     OR alias
     OR NOT
        kind
        MATCHES
        "^(SHARED_LIBRARY|MODULE_LIBRARY|STATIC_LIBRARY|OBJECT_LIBRARY|EXECUTABLE)$"
  )
    message(FATAL_ERROR "add_dice_core requires a local compiled target")
  endif()
  # Weak callback fallbacks can satisfy archive references before the linker
  # extracts strong handlers. Object libraries retain all handler objects.
  if(kind STREQUAL "STATIC_LIBRARY")
    message(FATAL_ERROR
            "add_dice_core does not support STATIC_LIBRARY targets; "
            "use an OBJECT_LIBRARY or SHARED_LIBRARY")
  endif()
  get_target_property(previous "${target}" DICE_ROLL_HEADER)
  if(previous)
    message(
      FATAL_ERROR "add_dice_core: '${target}' already has a configuration")
  endif()

  get_filename_component(source "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/.."
                         ABSOLUTE)
  get_filename_component(config "${config}" ABSOLUTE BASE_DIR
                         "${CMAKE_CURRENT_SOURCE_DIR}")
  set(generated "${CMAKE_CURRENT_BINARY_DIR}/${target}-dice")
  set(header "${generated}/dice.h")
  set(generator dice-cli)
  if(CMAKE_CROSSCOMPILING)
    _dice_add_host_cli()
    set(generator dice-cli-host)
  endif()
  set(import_args)
  foreach(directory IN LISTS CORE_IMPORT_PATHS)
    set(namespace)
    if(directory MATCHES "^([^=]+)=(.*)$")
      set(namespace "${CMAKE_MATCH_1}=")
      set(directory "${CMAKE_MATCH_2}")
    endif()
    if(directory STREQUAL "")
      message(FATAL_ERROR "add_dice_core: empty import directory")
    endif()
    get_filename_component(directory "${directory}" ABSOLUTE BASE_DIR
                           "${CMAKE_CURRENT_SOURCE_DIR}")
    list(APPEND import_args -I "${namespace}${directory}")
  endforeach()
  foreach(library IN LISTS CORE_IMPORTS)
    # Bare module names are shorthand for the Dice namespace.
    if(NOT library MATCHES "/")
      set(library "dice/${library}")
    endif()
    list(APPEND import_args --import "${library}")
  endforeach()

  # Makefile generators do not necessarily rebuild a custom command when only
  # its arguments change. Record the effective arguments as a dependency;
  # file(CONFIGURE) updates the timestamp only when the contents change.
  set(arguments "${generated}/roll-args.txt")
  file(CONFIGURE OUTPUT "${arguments}"
       CONTENT "@config@\n@import_args@\n" @ONLY)
  add_custom_command(
    OUTPUT "${generated}/dice.c" "${header}"
    COMMAND ${CMAKE_COMMAND} -E make_directory "${generated}"
    COMMAND $<TARGET_FILE:${generator}> ${import_args} "${config}" --output
            "${generated}" --depfile "${generated}/dice.d"
    DEPENDS ${generator} "${config}" "${arguments}"
    DEPFILE "${generated}/dice.d"
    VERBATIM)
  add_custom_target(${target}-dice-generate DEPENDS "${generated}/dice.c"
                                                    "${header}")

  # Separate downstream object targets can share IDs and generation
  # dependencies.
  set(interface "${target}-dice.h")
  add_library(${interface} INTERFACE)
  add_dependencies(${interface} ${target}-dice-generate)
  target_sources(${interface} INTERFACE "${header}")
  target_include_directories(
    ${interface} INTERFACE "${generated}" "${source}/include"
                           "${source}/deps/libvsync/include")
  target_compile_features(${interface} INTERFACE c_std_11)
  target_compile_definitions(
    ${interface} INTERFACE DICE_ROLLED=1 DICE_DISPATCH_MODULE
                           "DICE_CHECK_ROUTES=$<BOOL:${CORE_CHECK_ROUTES}>")
  set_target_properties(${interface}
                        PROPERTIES INTERFACE_POSITION_INDEPENDENT_CODE ON)
  if(CMAKE_SYSTEM_NAME STREQUAL "NetBSD")
    target_compile_definitions(${interface} INTERFACE _XOPEN_SOURCE=700)
  else()
    target_compile_definitions(${interface} INTERFACE _GNU_SOURCE)
  endif()
  find_package(Threads REQUIRED)
  target_link_libraries(${interface} INTERFACE Threads::Threads)
  target_link_libraries(${target} PRIVATE ${interface} ${CMAKE_DL_LIBS})
  target_include_directories(${target} PRIVATE "${source}/src/dice")
  set_target_properties(${target} PROPERTIES DICE_ROLL_HEADER "${header}")
  target_sources(${target} PRIVATE "${generated}/dice.c")
  foreach(core pubsub mempool)
    _dice_source(${target} "${source}/src/dice/${core}.c" 0 TRUE)
  endforeach()
endfunction()

function(add_dice_mods target)
  if(NOT TARGET "${target}")
    message(FATAL_ERROR "add_dice_mods: target '${target}' does not exist")
  endif()
  get_target_property(header "${target}" DICE_ROLL_HEADER)
  if(NOT header)
    message(
      FATAL_ERROR
        "add_dice_mods: call add_dice_core(${target} config.dice) first")
  endif()
  get_target_property(selected "${target}" DICE_ROLL_MODULES)
  if(NOT selected)
    set(selected)
  endif()
  foreach(module IN LISTS ARGN)
    string(REPLACE "-" "_" module "${module}")
    string(REGEX REPLACE "^dice_" "" module "${module}")
    if(NOT module MATCHES "^[a-z0-9_]+$")
      message(FATAL_ERROR "add_dice_mods: invalid Dice module '${module}'")
    endif()
    if(module IN_LIST selected)
      message(FATAL_ERROR "add_dice_mods: duplicate module '${module}'")
    endif()
    list(APPEND selected "${module}")
    set(catalog "dice-module-${module}")
    if(NOT TARGET "${catalog}")
      message(FATAL_ERROR "add_dice_mods: unknown or unsupported module '${module}'")
    endif()
    get_target_property(sources "${catalog}" DICE_MODULE_SOURCES)
    get_target_property(options "${catalog}" DICE_MODULE_OPTIONS)
    target_link_libraries(${target} PRIVATE "${catalog}")
    string(TOUPPER "${module}" slot)
    foreach(path IN LISTS sources)
      _dice_source(${target} "${path}" "SLOT_DICE_${slot}" FALSE ${options})
    endforeach()
  endforeach()
  set_target_properties(${target} PROPERTIES DICE_ROLL_MODULES "${selected}")
endfunction()

# Register one interceptor implementation for all Roll configurations.
# When the embedded core exists, also expose its selectable object target.
function(dice_add_interpose_module module)
  cmake_parse_arguments(PARSE_ARGV 1 MOD "" ""
    "SOURCES;INCLUDE_DIRECTORIES;COMPILE_OPTIONS;DEPENDENCIES;LINK_LIBRARIES")
  if(MOD_UNPARSED_ARGUMENTS OR NOT MOD_SOURCES OR
     NOT module MATCHES "^[a-z0-9_]+$")
    message(FATAL_ERROR "dice_add_interpose_module(${module}): invalid arguments or missing SOURCES")
  endif()
  set(catalog "dice-module-${module}")
  if(TARGET "${catalog}")
    message(FATAL_ERROR "dice_add_interpose_module: duplicate module '${module}'")
  endif()
  set(sources)
  foreach(path IN LISTS MOD_SOURCES)
    get_filename_component(path "${path}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    list(APPEND sources "${path}")
  endforeach()
  add_library(${catalog} INTERFACE)
  set_target_properties(${catalog} PROPERTIES
    DICE_MODULE_SOURCES "${sources}"
    DICE_MODULE_OPTIONS "${MOD_COMPILE_OPTIONS}")
  if(MOD_INCLUDE_DIRECTORIES)
    target_include_directories(${catalog} INTERFACE ${MOD_INCLUDE_DIRECTORIES})
  endif()
  if(MOD_LINK_LIBRARIES)
    target_link_libraries(${catalog} INTERFACE ${MOD_LINK_LIBRARIES})
  endif()
  if(MOD_DEPENDENCIES)
    add_dependencies(${catalog} ${MOD_DEPENDENCIES})
  endif()
  if(TARGET dice-roll-core)
    set(target "dice-roll-${module}")
    get_target_property(header dice-roll-core DICE_ROLL_HEADER)
    get_filename_component(source "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/.." ABSOLUTE)
    add_library(${target} OBJECT EXCLUDE_FROM_ALL)
    target_link_libraries(${target} PRIVATE dice-roll-core-dice.h ${CMAKE_DL_LIBS})
    target_include_directories(${target} PRIVATE "${source}/src/dice")
    set_target_properties(${target} PROPERTIES DICE_ROLL_HEADER "${header}")
    add_dice_mods(${target} ${module})
  endif()
endfunction()
