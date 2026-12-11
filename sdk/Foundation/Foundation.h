// Minimal Darwin surface: Foundation + CoreFoundation bits used by the tweak.
#ifndef PC_STUB_FOUNDATION_H
#define PC_STUB_FOUNDATION_H

#include <stdarg.h>
#include <stdint.h>
#include <stddef.h>
#include <objc/runtime.h>
#include <dispatch/dispatch.h>

typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double NSTimeInterval;
typedef unsigned long NSUInteger;

#define NSUTF8StringEncoding 4
#define NSDocumentDirectory 9
#define NSUserDomainMask 1
#define NSUTF8StringEncoding_ 4
#define NSTemporaryDirectory_PLACEHOLDER 0

typedef struct _NSRange { NSUInteger location; NSUInteger length; } NSRange;
typedef struct CGPoint { double x, y; } CGPoint;
typedef struct CGSize { double width, height; } CGSize;
typedef struct CGRect { CGPoint origin; CGSize size; } CGRect;

@class NSString, NSData, NSArray, NSDictionary, NSError, NSURL, NSUUID;

__attribute__((objc_root_class))
@interface NSObject
+ (id)alloc;
+ (id)new;
+ (Class)class;
- (id)init;
- (id)retain;
- (void)release;
- (id)autorelease;
- (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)respondsToSelector:(SEL)sel;
- (id)performSelector:(SEL)sel;
- (id)performSelector:(SEL)sel withObject:(id)obj;
- (BOOL)isEqual:(id)other;
- (NSUInteger)hash;
- (NSString *)description;
@end

@interface NSString : NSObject
+ (instancetype)stringWithUTF8String:(const char *)s;
+ (instancetype)stringWithFormat:(NSString *)fmt, ...;
+ (instancetype)stringWithString:(NSString *)s;
- (instancetype)initWithFormat:(NSString *)fmt, ...;
- (instancetype)initWithFormat:(NSString *)fmt arguments:(va_list)args;
- (instancetype)initWithUTF8String:(const char *)s;
- (const char *)UTF8String;
- (NSUInteger)length;
- (BOOL)isEqualToString:(NSString *)s;
- (BOOL)hasPrefix:(NSString *)s;
- (NSString *)stringByAppendingString:(NSString *)s;
- (NSString *)stringByAppendingPathComponent:(NSString *)s;
- (NSData *)dataUsingEncoding:(NSUInteger)enc;
@end

@interface NSMutableString : NSString
@end

@interface NSData : NSObject
+ (instancetype)dataWithBytes:(const void *)bytes length:(NSUInteger)len;
+ (instancetype)dataWithContentsOfFile:(NSString *)path;
- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)flag;
- (const void *)bytes;
- (NSUInteger)length;
@end

@interface NSArray : NSObject
+ (instancetype)arrayWithObjects:(const id *)objects count:(NSUInteger)cnt;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)i;
- (id)objectAtIndexedSubscript:(NSUInteger)i;
- (id)firstObject;
- (NSUInteger)countByEnumeratingWithState:(void *)state objects:(id *)buf count:(NSUInteger)len;
@end

@interface NSMutableArray : NSArray
- (void)addObject:(id)obj;
@end

@interface NSDictionary : NSObject
- (id)objectForKey:(id)key;
- (id)objectForKeyedSubscript:(id)key;
@end

@interface NSFileHandle : NSObject
+ (instancetype)fileHandleForWritingAtPath:(NSString *)path;
- (unsigned long long)seekToEndOfFile;
- (void)writeData:(NSData *)data;
- (void)closeFile;
@end

@interface NSURL : NSObject
@end

@interface NSError : NSObject
@end

@interface NSBundle : NSObject
+ (NSBundle *)mainBundle;
- (NSDictionary *)infoDictionary;
- (id)objectForInfoDictionaryKey:(NSString *)key;
- (NSString *)bundlePath;
@end

@interface NSProcessInfo : NSObject
+ (NSProcessInfo *)processInfo;
- (NSDictionary *)environment;
@end

#ifdef __cplusplus
extern "C" {
#endif

void NSLog(NSString *fmt, ...);
NSArray *NSSearchPathForDirectoriesInDomains(NSUInteger dir, NSUInteger mask, BOOL expand);
NSString *NSTemporaryDirectory(void);
NSString *NSHomeDirectory(void);
Class NSClassFromString(NSString *name);
NSString *NSStringFromClass(Class cls);
NSString *NSStringFromSelector(SEL sel);

#ifdef __cplusplus
}
#endif

#endif
