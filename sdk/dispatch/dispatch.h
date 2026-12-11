// Minimal libdispatch surface.
#ifndef PC_STUB_DISPATCH_H
#define PC_STUB_DISPATCH_H
#include <stdint.h>
#include <stddef.h>
typedef void *dispatch_queue_t;
typedef long dispatch_once_t;
#define DISPATCH_QUEUE_SERIAL ((void *)0)
typedef void *dispatch_source_t;
typedef uint64_t dispatch_time_t;
typedef void (^dispatch_block_t)(void);
typedef struct dispatch_source_type_s *dispatch_source_type_t;
extern const dispatch_source_type_t DISPATCH_SOURCE_TYPE_TIMER;
#define DISPATCH_TIME_NOW 0ull
#define NSEC_PER_MSEC 1000000ull
#define NSEC_PER_SEC 1000000000ull
#ifdef __cplusplus
extern "C" {
#endif
dispatch_queue_t dispatch_get_main_queue(void);
dispatch_queue_t dispatch_get_global_queue(long priority, unsigned long flags);
dispatch_queue_t dispatch_queue_create(const char *label, void *attr);
void dispatch_async(dispatch_queue_t q, dispatch_block_t block);
void dispatch_sync(dispatch_queue_t q, dispatch_block_t block);
void dispatch_once(long *predicate, dispatch_block_t block);
dispatch_time_t dispatch_time(dispatch_time_t when, int64_t delta);
dispatch_time_t dispatch_walltime(const void *when, int64_t delta);
dispatch_source_t dispatch_source_create(dispatch_source_type_t type, uintptr_t handle,
                                         unsigned long mask, dispatch_queue_t q);
void dispatch_source_set_timer(dispatch_source_t src, dispatch_time_t start,
                               uint64_t interval, uint64_t leeway);
void dispatch_source_set_event_handler(dispatch_source_t src, dispatch_block_t handler);
void dispatch_resume(dispatch_source_t obj);
void dispatch_suspend(dispatch_source_t obj);
#ifdef __cplusplus
}
#endif
#endif
