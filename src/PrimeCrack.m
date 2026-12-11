// PrimeCrack — license bypass for the "Prime Antiban 5.0" build of Liên Quân Mobile.
//
// Two independent key gates run in this app:
//
//   A. aovnet.framework/aovnet  — WtHaxVN / Prime Antiban. Key is checked with
//      GET <base>/catalog.php?key=<KEY> (200 = ok, 401 = "Sai Key server").
//      Until that returns ok it parks an APIClientOverlayWindow on screen and
//      an ASStatusView login/expired form inside it. The "activated" bit lives
//      at aovnet VA 0x449b71a (__DATA, zero-filled), set to 1 by the success
//      path at 0x310cbb8 right before the status string becomes "ĐÃ KÍCH HOẠT".
//
//   B. Data/Raw/finn.dylib — PPAPIKey SDK. Presents PPEnterKeyView, shows the
//      UDID in PPUDIDAlertView, and reports state through getDeviceKey /
//      getKeyExpire / getKeyAmount.
//
//   C. Frameworks/Utilityii6.framework/Utilityii6 — added by the same build,
//      loaded by kgvn and again by UnityFramework. It is the author's telemetry
//      channel: a WebSocket to /live/events, analytics.* event names, keychain
//      items named com.apple.*, and the OS build in the payload. Its one class,
//      _CANMtJHaXlauLMaHUX, is a view controller carrying a server-supplied
//      title/message pair — the "your version is dead" screen. It is not a key
//      gate, but it can cover the game, so its content is suppressed.
//
// This dylib neutralises both: the blocking views stop taking touches, the
// dialogs stop appearing, the key getters answer with a permanently valid
// value, and the aovnet "activated" bit is pinned to 1.
//
// Everything is hooked at the ObjC message level. aovnet is control-flow
// flattened (OLLVM), so byte patching its decision points is not practical;
// the ObjC surface is intact and is the correct seam.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <string.h>
#import <stdarg.h>
#import <unistd.h>

#pragma mark - logging

static NSString *gLogPath = nil;
static dispatch_queue_t gLogQueue = nil;

static void PCLog(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);

    NSLog(@"[PrimeCrack] %@", msg);

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gLogQueue = dispatch_queue_create("com.primecrack.log", DISPATCH_QUEUE_SERIAL);
        NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        NSString *dir = dirs.count ? dirs[0] : NSTemporaryDirectory();
        gLogPath = [dir stringByAppendingPathComponent:@"PrimeCrack.log"];
    });

    NSString *line = [msg stringByAppendingString:@"\n"];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    dispatch_async(gLogQueue, ^{
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
        if (fh) {
            @try { [fh seekToEndOfFile]; [fh writeData:data]; }
            @finally { [fh closeFile]; }
        } else {
            [data writeToFile:gLogPath atomically:YES];
        }
    });
}

#pragma mark - image helpers

static uintptr_t PCImageBase(const char *needle) {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, needle)) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

// Returns a pointer to vmaddr inside the named image only if that address falls
// in a writable segment. Returns NULL otherwise, so a wrong base can never turn
// into a stray write into someone else's mapping.
static void *PCWritablePtr(uintptr_t base, uint64_t vmaddr) {
    if (!base) return NULL;
    const struct mach_header_64 *hdr = (const struct mach_header_64 *)base;
    if (hdr->magic != MH_MAGIC_64) return NULL;

    const uint8_t *p = (const uint8_t *)base + sizeof(struct mach_header_64);
    const uint8_t *end = p + hdr->sizeofcmds;
    for (uint32_t i = 0; i < hdr->ncmds && p + sizeof(struct load_command) <= end; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmdsize < sizeof(struct load_command)) return NULL;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (vmaddr >= seg->vmaddr && vmaddr < seg->vmaddr + seg->vmsize) {
                if (!(seg->initprot & VM_PROT_WRITE)) return NULL;
                return (void *)(base + vmaddr);
            }
        }
        p += lc->cmdsize;
    }
    return NULL;
}

#pragma mark - hook plumbing

static IMP PCHook(Class cls, SEL sel, IMP replacement) {
    if (!cls || !sel) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) m = class_getClassMethod(cls, sel);
    if (!m) {
        PCLog(@"miss  %@ %@", NSStringFromClass(cls), NSStringFromSelector(sel));
        return NULL;
    }
    IMP old = method_getImplementation(m);
    method_setImplementation(m, replacement);
    PCLog(@"hook  %@ %@  %p -> %p", NSStringFromClass(cls), NSStringFromSelector(sel), old, replacement);
    return old;
}

#pragma mark - gate A: aovnet (Prime Antiban)

static IMP orig_makeKeyAndVisible = NULL;
static IMP orig_showLoginForm = NULL;
static IMP orig_showExpired = NULL;
static IMP orig_showLoginLoading = NULL;
static IMP orig_showLoginError = NULL;
static IMP orig_showUDIDAlert = NULL;
static IMP orig_overlayHitTest = NULL;
static IMP orig_statusHitTest = NULL;
static IMP orig_menuCreateInstance = NULL;
static IMP orig_menuGetImGuiView = NULL;
static IMP orig_menuShowOverlay = NULL;
static IMP orig_settingsBind = NULL;

static void pc_makeKeyAndVisible(id self, SEL _cmd) {
    PCLog(@"blocked -[APIClientOverlayWindow makeKeyAndVisible]");
}

static void pc_showLoginForm(id self, SEL _cmd, id t, id d, id p, id s, id c, int cd) {
    PCLog(@"blocked -[ASStatusView showLoginForm] title=%@", t);
}

static void pc_showExpired(id self, SEL _cmd, id t, id m, id ck, id cu, id ckey, int cd) {
    PCLog(@"blocked -[ASStatusView showExpired] title=%@", t);
}

static void pc_showLoginLoading(id self, SEL _cmd) {
    PCLog(@"blocked -[ASStatusView showLoginLoading]");
}

static void pc_showLoginError(id self, SEL _cmd, id msg) {
    PCLog(@"blocked -[ASStatusView showLoginError] %@", msg);
}

static void pc_showUDIDAlert(id self, SEL _cmd, id t, id m, id l, id r, id la, id ra) {
    PCLog(@"blocked -[ASStatusView showUDIDAlert] title=%@", t);
}

// Returning nil from hitTest: makes the overlay window transparent to touches
// without touching its visibility — the game keeps receiving input even if the
// window is already on screen before we hooked it.
static id pc_overlayHitTest(id self, SEL _cmd, CGPoint point, id event) {
    return nil;
}

static id pc_statusHitTest(id self, SEL _cmd, CGPoint point, id event) {
    return nil;
}

// The menu host is MenuLoad: +createInstance builds it, -GetImGuiView hands out
// the ImGui view, -showOverlay puts it on screen. +[MERMenuSettings85 bind] is
// what fills the menu with the saved control set. There is no +[MenuLoad bind] —
// that selector belongs to MERMenuSettings85.
static id pc_menuCreateInstance(id self, SEL _cmd) {
    PCLog(@"+[MenuLoad createInstance] — menu host built");
    return orig_menuCreateInstance ? ((id (*)(id, SEL))orig_menuCreateInstance)(self, _cmd) : nil;
}

static id pc_menuGetImGuiView(id self, SEL _cmd) {
    id v = orig_menuGetImGuiView ? ((id (*)(id, SEL))orig_menuGetImGuiView)(self, _cmd) : nil;
    PCLog(@"-[MenuLoad GetImGuiView] -> %p", v);
    return v;
}

static void pc_menuShowOverlay(id self, SEL _cmd) {
    PCLog(@"-[MenuLoad showOverlay] — menu shown");
    if (orig_menuShowOverlay) ((void (*)(id, SEL))orig_menuShowOverlay)(self, _cmd);
}

static void pc_settingsBind(id self, SEL _cmd) {
    PCLog(@"+[MERMenuSettings85 bind] — menu contents bound");
    if (orig_settingsBind) ((void (*)(id, SEL))orig_settingsBind)(self, _cmd);
}

static void PCInstallAovnetHooks(void) {
    Class statusView = objc_getClass("ASStatusView");
    Class overlayWin = objc_getClass("APIClientOverlayWindow");
    Class menuLoad   = objc_getClass("MenuLoad");

    if (statusView) {
        orig_showLoginForm = PCHook(statusView,
            @selector(showLoginFormWithTitle:description:placeholder:submitTitle:contactTitle:countdownFrom:),
            (IMP)pc_showLoginForm);
        orig_showExpired = PCHook(statusView,
            @selector(showExpiredWithTitle:message:changeKeyTitle:copyUDIDTitle:copyKeyTitle:countdownFrom:),
            (IMP)pc_showExpired);
        orig_showLoginLoading = PCHook(statusView, @selector(showLoginLoading), (IMP)pc_showLoginLoading);
        orig_showLoginError = PCHook(statusView, @selector(showLoginError:), (IMP)pc_showLoginError);
        orig_showUDIDAlert = PCHook(statusView,
            @selector(showUDIDAlertWithTitle:message:leftTitle:rightTitle:leftAction:rightAction:),
            (IMP)pc_showUDIDAlert);
        orig_statusHitTest = PCHook(statusView, @selector(hitTest:withEvent:), (IMP)pc_statusHitTest);
    }

    if (overlayWin) {
        orig_makeKeyAndVisible = PCHook(overlayWin, @selector(makeKeyAndVisible), (IMP)pc_makeKeyAndVisible);
        orig_overlayHitTest = PCHook(overlayWin, @selector(hitTest:withEvent:), (IMP)pc_overlayHitTest);
    }

    if (menuLoad) {
        orig_menuCreateInstance = PCHook(object_getClass(menuLoad), @selector(createInstance),
                                         (IMP)pc_menuCreateInstance);
        orig_menuGetImGuiView = PCHook(menuLoad, @selector(GetImGuiView), (IMP)pc_menuGetImGuiView);
        orig_menuShowOverlay = PCHook(menuLoad, @selector(showOverlay), (IMP)pc_menuShowOverlay);
    }

    Class settings = objc_getClass("MERMenuSettings85");
    if (settings) {
        orig_settingsBind = PCHook(object_getClass(settings), @selector(bind), (IMP)pc_settingsBind);
    }
}

#pragma mark - gate A: activated bit

static void PCStartActivatedTimer(void) {
    static BOOL started = NO;
    if (started) return;
    started = YES;

    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                     dispatch_get_main_queue());
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0),
                              200ull * NSEC_PER_MSEC, 50ull * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(timer, ^{
        uintptr_t base = PCImageBase("aovnet.framework");
        uint8_t *flag = (uint8_t *)PCWritablePtr(base, 0x449b71a);
        if (!flag) return;
        if (*flag != 1) {
            *flag = 1;
            PCLog(@"activated bit set (aovnet base 0x%lx)", (unsigned long)base);
        }
    });
    dispatch_resume(timer);
}

#pragma mark - gate B: finn.dylib PPAPIKey

static IMP orig_enterKeyShow = NULL;
static IMP orig_udidAlertShow = NULL;
static IMP orig_getDeviceKey = NULL;
static IMP orig_getKeyExpire = NULL;
static IMP orig_getKeyAmount = NULL;
static IMP orig_guardHitTest = NULL;
static IMP orig_hideScreenHitTest = NULL;
static IMP orig_passWindowHitTest = NULL;
static IMP orig_guardSetHidden = NULL;

static id pc_enterKeyShow(id self, SEL _cmd, id view, id title, id msg, id ok, id contact,
                          id contactUrl, id placeholder, double timeout, id onSubmit) {
    PCLog(@"blocked +[PPEnterKeyView showInView:] title=%@", title);
    return nil;
}

static id pc_udidAlertShow(id self, SEL _cmd, id view, id title, id msg, id getText,
                           double timeout, id onGet) {
    PCLog(@"blocked +[PPUDIDAlertView showInView:] title=%@", title);
    return nil;
}

static id pc_getDeviceKey(id self, SEL _cmd) {
    return @"PRIMECRACK-PRIMECRACK-PRIMECRACK";
}

static id pc_getKeyExpire(id self, SEL _cmd) {
    return @"2099-12-31 23:59:59";
}

static id pc_getKeyAmount(id self, SEL _cmd) {
    return @"999999";
}

static id pc_guardHitTest(id self, SEL _cmd, CGPoint point, id event) {
    return nil;
}

static id pc_hideScreenHitTest(id self, SEL _cmd, CGPoint point, id event) {
    return nil;
}

static id pc_passWindowHitTest(id self, SEL _cmd, CGPoint point, id event) {
    return nil;
}

static void pc_guardSetHidden(id self, SEL _cmd, BOOL hidden) {
    if (orig_guardSetHidden) ((void (*)(id, SEL, BOOL))orig_guardSetHidden)(self, _cmd, YES);
}

static void PCInstallFinnHooks(void) {
    Class apiKey    = objc_getClass("PPAPIKey");
    Class enterKey  = objc_getClass("PPEnterKeyView");
    Class udidAlert = objc_getClass("PPUDIDAlertView");
    Class guardView = objc_getClass("PPGuardView");
    Class hideView  = objc_getClass("PPHideScreenShowView");
    Class passWin   = objc_getClass("PPPassWindow");

    if (enterKey) {
        orig_enterKeyShow = PCHook(object_getClass(enterKey),
            @selector(showInView:title:message:okText:contactText:contactUrl:placeholder:timeout:onSubmit:),
            (IMP)pc_enterKeyShow);
    }
    if (udidAlert) {
        orig_udidAlertShow = PCHook(object_getClass(udidAlert),
            @selector(showInView:title:message:getText:timeout:onGet:), (IMP)pc_udidAlertShow);
    }
    if (apiKey) {
        orig_getDeviceKey  = PCHook(apiKey, @selector(getDeviceKey),  (IMP)pc_getDeviceKey);
        orig_getKeyExpire  = PCHook(apiKey, @selector(getKeyExpire),  (IMP)pc_getKeyExpire);
        orig_getKeyAmount  = PCHook(apiKey, @selector(getKeyAmount),  (IMP)pc_getKeyAmount);
    }
    if (guardView) {
        orig_guardHitTest   = PCHook(guardView, @selector(hitTest:withEvent:), (IMP)pc_guardHitTest);
        orig_guardSetHidden = PCHook(guardView, @selector(setHidden:), (IMP)pc_guardSetHidden);
    }
    if (hideView) {
        orig_hideScreenHitTest = PCHook(hideView, @selector(hitTest:withEvent:), (IMP)pc_hideScreenHitTest);
    }
    if (passWin) {
        orig_passWindowHitTest = PCHook(passWin, @selector(hitTest:withEvent:), (IMP)pc_passWindowHitTest);
    }
}

#pragma mark - layer C: Utilityii6 (author telemetry + server popup)

static IMP orig_u6ViewDidLoad = NULL;
static IMP orig_u6ViewWillAppear = NULL;

// The controller's only job is to show bTitle/bMsg. Skipping viewDidLoad leaves
// it empty; hiding the view on appear keeps it from covering the game even if
// something already built the hierarchy before this hook landed.
static void pc_u6ViewDidLoad(id self, SEL _cmd) {
    PCLog(@"blocked -[_CANMtJHaXlauLMaHUX viewDidLoad]");
}

static void pc_u6ViewWillAppear(id self, SEL _cmd, BOOL animated) {
    PCLog(@"blocked -[_CANMtJHaXlauLMaHUX viewWillAppear:]");
    UIView *view = [self view];
    if (view) [view setHidden:YES];
}

static void PCInstallUtilityHooks(void) {
    Class popup = objc_getClass("_CANMtJHaXlauLMaHUX");
    if (!popup) {
        PCLog(@"miss  _CANMtJHaXlauLMaHUX (Utilityii6 not loaded)");
        return;
    }
    orig_u6ViewDidLoad = PCHook(popup, @selector(viewDidLoad), (IMP)pc_u6ViewDidLoad);
    orig_u6ViewWillAppear = PCHook(popup, @selector(viewWillAppear:), (IMP)pc_u6ViewWillAppear);
}

#pragma mark - loader

// Both entry points funnel here so a hook set can never be installed twice —
// a second install would point an "original" at our own replacement and
// recurse on the first call.
static void PCMaybeInstall(void) {
    static BOOL aovnetDone = NO, finnDone = NO, utilityDone = NO;

    if (!utilityDone && PCImageBase("Utilityii6.framework")) {
        utilityDone = YES;
        PCInstallUtilityHooks();
    }

    if (!aovnetDone && PCImageBase("aovnet.framework")) {
        aovnetDone = YES;
        PCInstallAovnetHooks();
        PCStartActivatedTimer();
    }
    if (!finnDone && PCImageBase("finn.dylib")) {
        finnDone = YES;
        PCInstallFinnHooks();
    }
}

static void PCImageAdded(const struct mach_header *mh, intptr_t slide) {
    (void)mh; (void)slide;
    PCMaybeInstall();
}

__attribute__((constructor))
static void PrimeCrackInit(void) {
    PCLog(@"PrimeCrack loaded (pid %d)", getpid());
    _dyld_register_func_for_add_image(PCImageAdded);
    // Images already mapped before this dylib loaded still need their hooks.
    PCMaybeInstall();
}
