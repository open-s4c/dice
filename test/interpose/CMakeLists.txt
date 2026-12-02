# Copyright (C) 2025 Huawei Technologies Co., Ltd.                             #
# SPDX-License-Identifier: 0BSD                                                #

set(INCL_malloc "<dice/events/malloc.h>")
set(FUNS_malloc malloc calloc realloc free posix_memalign aligned_alloc)
if(NOT APPLE)
  list(APPEND INCL_malloc "<malloc.h>")
  list(APPEND FUNS_malloc malloc_usable_size)
endif()

set(INCL_memcpy "<dice/events/memcpy.h>")
set(FUNS_memcpy memcpy memmove)
if(${DICE_MEMSET})
  set(FUNS_memcpy ${FUNS_memcpy} memset)
endif()

set(INCL_mman "<dice/events/mman.h>")
set(FUNS_mman mmap munmap)

set(INCL_pthread_create "<dice/events/pthread.h>")
set(FUNS_pthread_create pthread_create pthread_join)

set(INCL_pthread_mutex ${INCL_pthread_create})
set(FUNS_pthread_mutex pthread_mutex_lock pthread_mutex_unlock
                       pthread_mutex_trylock)

if(HAVE_PTHREAD_CLOCKLOCK_CLOCKWAIT)
  set(FUNS_pthread_mutex ${FUNS_pthread_mutex} pthread_mutex_clocklock)
endif()

if(NOT APPLE)
  set(FUNS_pthread_mutex ${FUNS_pthread_mutex} pthread_mutex_timedlock)
endif()

set(INCL_pthread_cond ${INCL_pthread_create})
set(FUNS_pthread_cond pthread_cond_wait pthread_cond_timedwait
                      pthread_cond_signal pthread_cond_broadcast)

if(HAVE_PTHREAD_CLOCKLOCK_CLOCKWAIT)
  set(FUNS_pthread_cond ${FUNS_pthread_cond} pthread_cond_clockwait)
endif()

set(INCL_pthread_rwlock ${INCL_pthread_create})
set(FUNS_pthread_rwlock
    pthread_rwlock_rdlock pthread_rwlock_tryrdlock pthread_rwlock_wrlock
    pthread_rwlock_trywrlock pthread_rwlock_unlock)

if(NOT APPLE)
  set(FUNS_pthread_rwlock ${FUNS_pthread_rwlock} pthread_rwlock_timedrdlock
                          pthread_rwlock_timedwrlock)
  set(INCL_pthread_spinlock ${INCL_pthread_create})
  set(FUNS_pthread_spinlock ${FUNS_pthread_spinlock} pthread_spin_lock
                            pthread_spin_trylock pthread_spin_unlock)
endif()

set(INCL_sem "<dice/events/semaphore.h>")
set(FUNS_sem sem_post sem_wait sem_trywait)
if(NOT APPLE)
  set(FUNS_sem ${FUNS_sem} sem_timedwait)
endif()

# TODO: create special tests for CHAIN_INTERCEPT_EVENT chain. Currently, we can only
# test CHAIN_INTERCEPT_BEFORE and CHAIN_INTERCEPT_AFTER.
set(INCL_annotate_rwlock "<dice/events/annotate_rwlock.h>")
set(FUNS_annotate_rwlock AnnotateRWLockCreate AnnotateRWLockDestroy
                         AnnotateRWLockAcquired AnnotateRWLockReleased)

set(FUNS_cxa __cxa_guard_acquire __cxa_guard_release __cxa_guard_abort)
set(INCL_cxa "<dice/events/cxa.h>")

set(MODS
    mman
    # annotate_rwlock: disabled until CHAIN_INTERCEPT_EVENT can be tested
    pthread_create
    pthread_mutex
    pthread_cond
    pthread_rwlock
    sem
    cxa)

if(${ENABLE_SANITIZER})
  message(STATUS "Ignoring malloc tests")
else()
  # malloc does not play well with the sanitizers
  set(MODS ${MODS} malloc)
endif()

if(NOT APPLE)
  set(MODS ${MODS} memcpy pthread_spinlock)
endif()

# Use the same generator as external Roll modules while preserving the
# traditional built-in preload tests and their platform-specific options.
foreach(MOD IN LISTS MODS)
  set(extra_args)
  if(MOD STREQUAL "malloc" AND CMAKE_SYSTEM_NAME STREQUAL "NetBSD")
    list(APPEND extra_args LINK_LIBRARIES jemalloc)
  endif()
  if(MOD STREQUAL "cxa")
    list(APPEND extra_args LINK_LIBRARIES stdc++)
  endif()
  if(MOD STREQUAL "memcpy" AND DICE_MEMSET)
    list(APPEND extra_args PRELOAD_TARGETS dice-wrap_memset dice-memcpy)
  endif()
  dice_add_interpose_test(
    ${MOD}
    HEADER ${INCL_${MOD}}
    FUNCTIONS ${FUNS_${MOD}}
    ${extra_args})
endforeach()

# Exercise the Roll-specific linking path in Dice CI as well. Keep the
# existing native preload test above, including under sanitizers.
if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND NOT ENABLE_SANITIZER)
  dice_add_interpose_test(
    mman
    CONFIG "${CMAKE_CURRENT_SOURCE_DIR}/mman.dice"
    HEADER ${INCL_mman}
    FUNCTIONS ${FUNS_mman})
endif()
