/* ztimer.h - one-shot timers in a binary min-heap.  Version 1.0 of the C interface.
 *
 * The library has no clock and no allocator.  The caller says what time it is (nanoseconds, never needing to be real time) and
 * lends the memory.  Nothing here is thread-safe: use one set of timers from one thread at a time, or lock around it.
 *
 *   ownership   You own the buffer you pass to ztimer_init, and it must outlive every use of the returned pointer.  The library
 *               never allocates, never frees, and never keeps a pointer past a call, except `user` (below).
 *   user        The `user` pointer is stored and handed back by ztimer_pop_expired, untouched; the library never dereferences it.
 *   handles     ztimer_add gives a handle.  After the timer fires or is cancelled the handle is stale: ztimer_cancel on it
 *               returns ZTIMER_ERR_STALE even when the slot has been reused.  The all-zero handle is never valid.
 *   order       Timers come out earliest deadline first; equal deadlines in the order they were added.
 *   errors      Functions that can fail return 0 or a negative ZTIMER_ERR_* code; ztimer_strerror describes a code.
 *   ABI         Within 1.x: the names, the argument types, the codes and the layout of ztimer_handle do not change. New functions
 *               may be added (the minor number grows).  ztimer_abi_version() returns (major << 16) | minor of the library you linked.
 */
#ifndef ZTIMER_H
#define ZTIMER_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define ZTIMER_ABI_MAJOR 1
#define ZTIMER_ABI_MINOR 0

typedef struct ztimer ztimer; /* opaque */

typedef struct ztimer_handle {
    uint32_t index;
    uint32_t generation;
} ztimer_handle;

enum {
    ZTIMER_OK = 0,
    ZTIMER_ERR_FULL = -1,  /* no free slot */
    ZTIMER_ERR_ARG = -2,   /* a null pointer or an impossible value */
    ZTIMER_ERR_STALE = -3, /* the handle names a timer that is gone */
    ZTIMER_ERR_EMPTY = -4  /* no timer, or none that is due */
};

/* (major << 16) | minor of the library at run time: compare its major with ZTIMER_ABI_MAJOR before using anything else. */
uint32_t ztimer_abi_version(void);

/* The number of bytes of memory that a set of `capacity` timers needs. */
size_t ztimer_memory_size(uint32_t capacity);

/* Lay a set of timers out in `mem` (8-byte aligned, `mem_len` >= ztimer_memory_size(capacity), capacity >= 1).
 * Returns the set (it is `mem` itself or a pointer into it), or NULL if an argument is wrong. */
ztimer *ztimer_init(void *mem, size_t mem_len, uint32_t capacity);

/* Schedule a timer at `deadline_ns`.  Stores its handle in *out (out may be NULL if you will never cancel it).
 * ZTIMER_ERR_FULL if no slot is free. */
int ztimer_add(ztimer *t, uint64_t deadline_ns, void *user, ztimer_handle *out);

/* Cancel a timer.  ZTIMER_ERR_STALE if it has fired, been cancelled, or never existed. */
int ztimer_cancel(ztimer *t, ztimer_handle h);

/* The earliest deadline, in *out.  ZTIMER_ERR_EMPTY if there is no timer. */
int ztimer_next_deadline(const ztimer *t, uint64_t *out);

/* Remove the earliest timer if its deadline is <= now_ns: its `user` pointer goes to *user_out and its (now stale) handle to
 * *handle_out; either may be NULL.  ZTIMER_ERR_EMPTY if no timer is due (call it in a loop to collect all that are). */
int ztimer_pop_expired(ztimer *t, uint64_t now_ns, void **user_out, ztimer_handle *handle_out);

/* The number of timers waiting. */
uint32_t ztimer_count(const ztimer *t);

/* A short English description of an error code (a string with static lifetime). */
const char *ztimer_strerror(int err);

#ifdef __cplusplus
}
#endif
#endif /* ZTIMER_H */
