// Minimal Darwin ABI surface for cross-compiling tweak dylibs on Linux.
// Declarations only — the real implementations come from the device at runtime
// via -undefined dynamic_lookup. Types here must match Apple's ABI exactly:
// id/Class/SEL are pointers, BOOL is signed char, NSInteger is long.
#ifndef PC_STUB_OBJC_H
#define PC_STUB_OBJC_H

#include <stddef.h>
#include <stdint.h>

typedef signed char BOOL;
#define YES ((BOOL)1)
#define NO  ((BOOL)0)
#define nil ((id)0)

typedef struct objc_object *id;
typedef struct objc_class *Class;
typedef struct objc_selector *SEL;
typedef struct objc_method *Method;
typedef struct objc_ivar *Ivar;
typedef struct objc_property *objc_property_t;
typedef id (*IMP)(id, SEL, ...);

#ifdef __cplusplus
extern "C" {
#endif

id objc_msgSend(id self, SEL op, ...);
id objc_msgSendSuper(void *super, SEL op, ...);
void objc_msgSend_stret(void *ret, id self, SEL op, ...);

Class objc_getClass(const char *name);
Class objc_lookUpClass(const char *name);
Class object_getClass(id obj);
Class class_getSuperclass(Class cls);
const char *class_getName(Class cls);
BOOL class_respondsToSelector(Class cls, SEL sel);

SEL sel_registerName(const char *name);
const char *sel_getName(SEL sel);
BOOL sel_isEqual(SEL a, SEL b);

Method class_getInstanceMethod(Class cls, SEL name);
Method class_getClassMethod(Class cls, SEL name);
IMP method_getImplementation(Method m);
IMP method_setImplementation(Method m, IMP imp);
void method_exchangeImplementations(Method a, Method b);
const char *method_getTypeEncoding(Method m);
SEL method_getName(Method m);

BOOL class_addMethod(Class cls, SEL name, IMP imp, const char *types);
BOOL class_addIvar(Class cls, const char *name, size_t size, uint8_t alignment,
                   const char *types);
BOOL class_isMetaClass(Class cls);

#ifdef __cplusplus
}
#endif

#endif
