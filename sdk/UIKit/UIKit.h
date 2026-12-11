// Minimal UIKit surface. The tweak only message-sends to these objects by type
// erasure, so declarations stay opaque on purpose.
#ifndef PC_STUB_UIKIT_H
#define PC_STUB_UIKIT_H

#import <Foundation/Foundation.h>

typedef struct CGPoint CGPoint;
typedef struct CGRect CGRect;
typedef struct CGSize CGSize;

@class UIWindow, UIView, UIViewController, UIColor, UIEvent, UITouch, UIScreen;

@interface UIColor : NSObject
@end

@interface UIEvent : NSObject
@end

@interface UITouch : NSObject
@end

@interface UIResponder : NSObject
- (BOOL)becomeFirstResponder;
@end

@interface UIView : UIResponder
- (id)hitTest:(CGPoint)point withEvent:(UIEvent *)event;
- (void)setHidden:(BOOL)hidden;
- (void)setAlpha:(double)alpha;
- (void)setUserInteractionEnabled:(BOOL)enabled;
- (void)setBackgroundColor:(UIColor *)color;
- (void)addSubview:(UIView *)view;
- (void)removeFromSuperview;
- (void)layoutSubviews;
@end

@interface UIViewController : UIResponder
- (UIView *)view;
- (void)viewDidLoad;
- (void)viewWillAppear:(BOOL)animated;
- (void)viewDidDisappear:(BOOL)animated;
- (void)viewDidAppear:(BOOL)animated;
- (void)presentViewController:(UIViewController *)vc animated:(BOOL)animated completion:(void (^)(void))completion;
- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void (^)(void))completion;
@end

@interface UIWindow : UIView
- (void)makeKeyAndVisible;
- (void)makeKeyWindow;
@end

@interface UIScreen : NSObject
+ (UIScreen *)mainScreen;
- (CGRect)bounds;
@end

@interface UIApplication : UIResponder
+ (UIApplication *)sharedApplication;
- (UIWindow *)keyWindow;
@end

#endif
