#import <AppKit/AppKit.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <dispatch/dispatch.h>
#import <signal.h>
#import <time.h>

enum { EV_NONE = 0, EV_TICK, EV_TOGGLE, EV_ACTIVATE, EV_TOGGLE_DISPLAY_SLEEP, EV_QUIT };
enum { ASSERT_NONE = 0, ASSERT_DISPLAY = 1, ASSERT_SYSTEM = 2 };

#define WAKE_SUBTYPE 0x4352
#define WAKE_MAGIC   0x43524E4BL

static const struct { __unsafe_unretained NSString *title; NSInteger secs; } kPresets[] = {
    { @"Indefinitely", 0 }, { @"15 Minutes", 900 }, { @"30 Minutes", 1800 },
    { @"1 Hour", 3600 },    { @"2 Hours", 7200 },   { @"5 Hours", 18000 },
};
#define PRESET_COUNT (sizeof(kPresets) / sizeof(kPresets[0]))

static int32_t g_pending_kind = EV_NONE;
static uint64_t g_pending_arg = 0;

static NSStatusItem *g_status_item;
static NSImage *g_idle_icon, *g_active_icon;
static NSMenu *g_menu;
static NSMenuItem *g_status_row, *g_toggle_item, *g_display_item, *g_preset_items[PRESET_COUNT];
static dispatch_source_t g_sigint, g_sigterm;

static IOPMAssertionID g_assertion_id = kIOPMNullAssertionID;
static uint32_t g_assertion_mode = ASSERT_NONE;
static uint64_t g_last_tick_ns = 0;

static void post_event(int32_t kind, uint64_t arg) {
    if (g_pending_kind != EV_QUIT) {
        g_pending_kind = kind;
        g_pending_arg = arg;
    }
}

static int32_t take_event(uint64_t *out_arg) {
    int32_t kind = g_pending_kind;
    if (kind == EV_NONE) return EV_NONE;
    *out_arg = g_pending_arg;
    g_pending_kind = EV_NONE;
    g_pending_arg = 0;
    if (kind == EV_ACTIVATE) g_last_tick_ns = 0;
    return kind;
}

static NSString *nsstr(const uint8_t *ptr, uint64_t len) {
    if (len == 0) return @"";
    return [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding] ?: @"";
}

int32_t crank_mac_set_assertion(uint32_t mode) {
    if (mode == g_assertion_mode) return 0;
    IOPMAssertionID new_id = kIOPMNullAssertionID;
    if (mode != ASSERT_NONE) {
        CFStringRef type = (mode == ASSERT_DISPLAY)
            ? kIOPMAssertionTypePreventUserIdleDisplaySleep
            : kIOPMAssertionTypePreventUserIdleSystemSleep;
        /* Acquire before releasing the previous assertion to avoid a sleep gap. */
        IOReturn rc = IOPMAssertionCreateWithName(
            type, kIOPMAssertionLevelOn, CFSTR("Crank keep-awake active"), &new_id);
        if (rc != kIOReturnSuccess) return (int32_t)rc;
    }
    if (g_assertion_id != kIOPMNullAssertionID) IOPMAssertionRelease(g_assertion_id);
    g_assertion_id = new_id;
    g_assertion_mode = mode;
    return 0;
}

@interface CrankDelegate : NSObject <NSApplicationDelegate, NSMenuDelegate>
@end

@implementation CrankDelegate
- (void)onStatusClick:(id)sender {
    (void)sender;
    NSEvent *ev = [NSApp currentEvent];
    if (ev.type == NSEventTypeRightMouseDown ||
        (ev.modifierFlags & (NSEventModifierFlagControl | NSEventModifierFlagOption)) != 0) {
        g_status_item.menu = g_menu;
        [g_status_item.button performClick:nil];
    } else {
        post_event(EV_TOGGLE, 0);
    }
}
- (void)menuDidClose:(NSMenu *)m { (void)m; g_status_item.menu = nil; }
- (void)onEvent:(id)s { post_event((int32_t)[(NSMenuItem *)s tag], 0); }
- (void)onPreset:(id)s { post_event(EV_ACTIVATE, (uint64_t)[(NSMenuItem *)s tag]); }
- (void)applicationWillTerminate:(NSNotification *)n { (void)n; crank_mac_set_assertion(ASSERT_NONE); }
@end

static CrankDelegate *g_delegate;

static NSMenuItem *add_item(NSString *title, SEL action, NSString *key, NSInteger tag) {
    NSMenuItem *item = [g_menu addItemWithTitle:title action:action keyEquivalent:key];
    item.target = g_delegate;
    item.tag = tag;
    return item;
}

static dispatch_source_t install_signal(int sig) {
    signal(sig, SIG_IGN);
    dispatch_source_t src = dispatch_source_create(
        DISPATCH_SOURCE_TYPE_SIGNAL, (uintptr_t)sig, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(src, ^{
        [g_menu cancelTrackingWithoutAnimation];
        post_event(EV_QUIT, 0);
        NSEvent *ev = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                         location:NSZeroPoint modifierFlags:0 timestamp:0
                                     windowNumber:0 context:nil subtype:WAKE_SUBTYPE
                                            data1:WAKE_MAGIC data2:0];
        [NSApp postEvent:ev atStart:NO];
    });
    dispatch_resume(src);
    return src;
}

static NSImage *heart_icon(BOOL active) {
    enum { size = 18 };
    static const char idle[size][size + 1] = {
        "..................",
        "..................",
        "..#####....#####..",
        ".#######..#######.",
        "########..########",
        "##################",
        "##################",
        "##################",
        "##################",
        ".################.",
        "..##############..",
        "...############...",
        "....##########....",
        ".....########.....",
        "......######......",
        ".......####.......",
        "........##........",
        "..................",
    };
    static const char injected[size][size + 1] = {
        "......YYYYYY......",
        "........YY........",
        "........YY........",
        ".....YYYYYYYY.....",
        ".......YYYY.......",
        "..####.YYYY.####..",
        ".#####.YYYY.#####.",
        "######.YYYY.######",
        "######.YYYY.######",
        "######..YY..######",
        ".######.YY.######.",
        "..#####.YY.#####..",
        "...####....####...",
        "....##########....",
        ".....########.....",
        "......######......",
        ".......####.......",
        "........##........",
    };
    const char (*rows)[size + 1] = active ? injected : idle;
    NSBezierPath *heart = [NSBezierPath bezierPath];
    NSBezierPath *syringe = active ? [NSBezierPath bezierPath] : nil;
    for (int y = 0; y < size; y++) {
        for (int x = 0; x < size;) {
            int start = x;
            char pixel = rows[y][x++];
            while (x < size && rows[y][x] == pixel) x++;
            if (pixel == '.') continue;
            NSBezierPath *path = pixel == '#' ? heart : syringe;
            [path appendBezierPathWithRect:NSMakeRect(start, y, x - start, 1)];
        }
    }

    NSColor *heartColor = active ? [NSColor colorWithSRGBRed:0.93 green:0.13 blue:0.24 alpha:1] : NSColor.blackColor;
    NSImage *icon = [NSImage imageWithSize:NSMakeSize(size, size) flipped:YES drawingHandler:^BOOL(NSRect rect) {
        (void)rect;
        [heartColor setFill];
        [heart fill];
        if (active) {
            // A half-point amber edge keeps the yellow visible on pale menu bars.
            [[NSColor colorWithSRGBRed:0.68 green:0.39 blue:0.02 alpha:1] setStroke];
            [syringe stroke];
            [[NSColor colorWithSRGBRed:1 green:0.83 blue:0.12 alpha:1] setFill];
            [syringe fill];
        }
        return YES;
    }];
    icon.template = !active;
    icon.accessibilityDescription = active ? @"Crank active" : @"Crank inactive";
    return icon;
}

int32_t crank_mac_init(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        g_delegate = [CrankDelegate new];
        [NSApp setDelegate:g_delegate];

        g_status_item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
        if (g_status_item.button == nil) return -1;

        NSStatusBarButton *btn = g_status_item.button;
        btn.target = g_delegate;
        btn.action = @selector(onStatusClick:);
        [btn sendActionOn:(NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown)];
        btn.font = [NSFont monospacedDigitSystemFontOfSize:12.0 weight:NSFontWeightMedium];
        g_idle_icon = heart_icon(NO);
        g_active_icon = heart_icon(YES);

        g_menu = [[NSMenu alloc] initWithTitle:@"Crank"];
        g_menu.autoenablesItems = NO;
        g_menu.delegate = g_delegate;

        g_status_row = [g_menu addItemWithTitle:@"Crank: Inactive" action:nil keyEquivalent:@""];
        g_status_row.enabled = NO;
        g_toggle_item = add_item(@"Keep Awake", @selector(onEvent:), @"", EV_TOGGLE);
        [g_menu addItem:[NSMenuItem separatorItem]];
        for (size_t i = 0; i < PRESET_COUNT; i++) {
            g_preset_items[i] = add_item(kPresets[i].title, @selector(onPreset:), @"", kPresets[i].secs);
        }
        [g_menu addItem:[NSMenuItem separatorItem]];
        g_display_item = add_item(@"Keep Display Awake", @selector(onEvent:), @"", EV_TOGGLE_DISPLAY_SLEEP);
        [g_menu addItem:[NSMenuItem separatorItem]];
        add_item(@"Quit Crank", @selector(onEvent:), @"q", EV_QUIT);

        g_sigint = install_signal(SIGINT);
        g_sigterm = install_signal(SIGTERM);
        [NSApp finishLaunching];
    }
    return 0;
}

int32_t crank_mac_wait_event(uint32_t enable_tick, uint64_t *out_arg) {
    *out_arg = 0;
    if (!enable_tick) g_last_tick_ns = 0;

    int32_t kind = take_event(out_arg);
    if (kind != EV_NONE) return kind;
    if (enable_tick && g_last_tick_ns == 0) g_last_tick_ns = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);

    for (;;) {
        @autoreleasepool {
            NSDate *until = [NSDate distantFuture];
            if (enable_tick) {
                uint64_t now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW);
                uint64_t target = g_last_tick_ns + NSEC_PER_SEC;
                if (now >= target) {
                    uint64_t elapsed = (now - g_last_tick_ns) / NSEC_PER_SEC;
                    g_last_tick_ns += elapsed * NSEC_PER_SEC;
                    *out_arg = elapsed;
                    return EV_TICK;
                }
                until = [NSDate dateWithTimeIntervalSinceNow:(double)(target - now) / 1e9];
            }

            NSEvent *ev = [NSApp nextEventMatchingMask:NSEventMaskAny
                                             untilDate:until
                                                inMode:NSDefaultRunLoopMode
                                               dequeue:YES];
            if (ev != nil && !(ev.type == NSEventTypeApplicationDefined &&
                               ev.subtype == WAKE_SUBTYPE && ev.data1 == WAKE_MAGIC)) {
                [NSApp sendEvent:ev];
                [NSApp updateWindows];
            }
            if ((kind = take_event(out_arg)) != EV_NONE) return kind;
        }
    }
}

void crank_mac_set_ui(
    uint32_t active, uint32_t keep_display_awake, uint64_t selected_preset_secs,
    const uint8_t *bar_title, uint64_t bar_title_len,
    const uint8_t *status_text, uint64_t status_text_len
) {
    @autoreleasepool {
        NSStatusBarButton *btn = g_status_item.button;
        NSImage *icon = active ? g_active_icon : g_idle_icon;
        if (btn.image != icon) btn.image = icon;

        NSString *title = nsstr(bar_title, bar_title_len);
        btn.title = title.length > 0 ? [@" " stringByAppendingString:title] : @"";
        btn.imagePosition = title.length > 0 ? NSImageLeft : NSImageOnly;

        NSString *status = nsstr(status_text, status_text_len);
        btn.toolTip = status;
        g_status_row.title = status;
        g_toggle_item.title = active ? @"Deactivate" : @"Keep Awake";

        for (size_t i = 0; i < PRESET_COUNT; i++) {
            bool on = active && (uint64_t)g_preset_items[i].tag == selected_preset_secs;
            g_preset_items[i].state = on ? NSControlStateValueOn : NSControlStateValueOff;
        }
        g_display_item.state = keep_display_awake ? NSControlStateValueOn : NSControlStateValueOff;
    }
}

void crank_mac_shutdown(void) {
    crank_mac_set_assertion(ASSERT_NONE);
    @autoreleasepool {
        dispatch_source_cancel(g_sigint);
        dispatch_source_cancel(g_sigterm);
        [[NSStatusBar systemStatusBar] removeStatusItem:g_status_item];
    }
}
