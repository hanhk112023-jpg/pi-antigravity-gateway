#ifndef PC_STUB_DYLD_H
#define PC_STUB_DYLD_H
#include <stdint.h>
struct mach_header;
struct mach_header_64;
#ifdef __cplusplus
extern "C" {
#endif
uint32_t _dyld_image_count(void);
const char *_dyld_get_image_name(uint32_t index);
const struct mach_header *_dyld_get_image_header(uint32_t index);
intptr_t _dyld_get_image_vmaddr_slide(uint32_t index);
void _dyld_register_func_for_add_image(void (*func)(const struct mach_header *mh, intptr_t slide));
void _dyld_register_func_for_remove_image(void (*func)(const struct mach_header *mh, intptr_t slide));
#ifdef __cplusplus
}
#endif
#endif
