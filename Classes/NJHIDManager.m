#import "NJHIDManager.h"

#import <IOKit/hidsystem/IOHIDLib.h>

// Uncomment (or pass -DHID_TRACE) to log HID matching / permission diagnostics.
// #define HID_TRACE

@implementation NJHIDManager {
    NSArray *_criteria;
    IOHIDManagerRef _manager;
}

- (id)initWithCriteria:(NSArray *)criteria
              delegate:(id <NJHIDManagerDelegate>)delegate
{
    if ((self = [super init])) {
        self.criteria = criteria;
        self.delegate = delegate;
    }
    return self;
}

- (void)dealloc {
    [self stop];
}

static void _input(void *ctx, IOReturn inResult, void *inSender, IOHIDValueRef value) {
    NJHIDManager *self = (__bridge NJHIDManager *)ctx;
    [self.delegate HIDManager:self valueChanged:value];
}

// Widen matching: match everything at the IOKit level and filter
// game controllers ourselves.
static BOOL _isControllerDevice(IOHIDDeviceRef device) {
    NSNumber *page = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR("PrimaryUsagePage"));
    NSNumber *usage = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR("PrimaryUsage"));
    if (!page || page.integerValue != kHIDPage_GenericDesktop)
        return NO;
    NSInteger u = usage ? usage.integerValue : 0;
    return u == kHIDUsage_GD_Joystick
        || u == kHIDUsage_GD_GamePad
        || u == kHIDUsage_GD_MultiAxisController;
}

static void _add(void *ctx, IOReturn inResult, void *inSender, IOHIDDeviceRef device) {
    NJHIDManager *self = (__bridge NJHIDManager *)ctx;
#ifdef HID_TRACE
    NSString *product = (__bridge NSString *)IOHIDDeviceGetProperty(device, CFSTR("Product"));
    NSNumber *usagePage = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR("PrimaryUsagePage"));
    NSNumber *usage = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR("PrimaryUsage"));
    NSLog(@"HID device seen: %@ (usage page %@, usage %@)",
          product ? product : @"<unknown>",
          usagePage ? usagePage : @"?",
          usage ? usage : @"?");
#endif
    if (!_isControllerDevice(device)) {
#ifdef HID_TRACE
        NSLog(@"HID device skipped (not a game controller).");
#endif
        return;
    }
#ifdef HID_TRACE
    NSLog(@"HID device added.");
#endif
    [self.delegate HIDManager:self deviceAdded:device];
    IOHIDDeviceRegisterInputValueCallback(device, _input, ctx);
}

static void _remove(void *ctx, IOReturn inResult, void *inSender, IOHIDDeviceRef device) {
    NJHIDManager *self = (__bridge NJHIDManager *)ctx;
#ifdef HID_TRACE
    NSLog(@"HID device removed.");
#endif
    [self.delegate HIDManager:self deviceRemoved:device];
}

- (void)start {
    if (self.running)
        return;

    // Input Monitoring ("listen event") permission; log if not granted.
    IOHIDAccessType listenAccess = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent);
    if (listenAccess != kIOHIDAccessTypeGranted) {
        NSLog(@"Enjoyable: Input Monitoring permission is %s; controller input will not work. "
              "Enable Enjoyable in System Settings → Privacy & Security → Input Monitoring.",
              listenAccess == kIOHIDAccessTypeDenied ? "denied" : "unknown");
        BOOL granted = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent);
        NSLog(@"Enjoyable: requested Input Monitoring access -> %s", granted ? "granted" : "not granted");
    }

    IOHIDManagerRef manager = IOHIDManagerCreate(kCFAllocatorDefault, kIOHIDOptionsTypeNone);
    // Match everything; controller filtering happens in _add.
    IOHIDManagerSetDeviceMatchingMultiple(manager, NULL);
    IOReturn ret = IOHIDManagerOpen(manager, kIOHIDOptionsTypeNone);
    if (ret != kIOReturnSuccess) {
        NSError *error = [NSError errorWithDomain:NSMachErrorDomain code:ret userInfo:nil];
        IOHIDManagerClose(manager, kIOHIDOptionsTypeNone);
        CFRelease(manager);
        [self.delegate HIDManager:self didError:error];
        NSLog(@"Error starting HID manager: %@.", error);
    } else {
        _manager = manager;
        IOHIDManagerScheduleWithRunLoop(_manager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        IOHIDManagerRegisterDeviceMatchingCallback(_manager, _add, (__bridge void *)self);
        IOHIDManagerRegisterDeviceRemovalCallback(_manager, _remove, (__bridge void *)self);
#ifdef HID_TRACE
        CFSetRef devices = IOHIDManagerCopyDevices(_manager);
        NSLog(@"HID manager matching %ld device(s).", devices ? (long)CFSetGetCount(devices) : 0);
        if (devices)
            CFRelease(devices);
#endif
        [self.delegate HIDManagerDidStart:self];
        NSLog(@"Started HID manager.");
    }
}

- (void)stop {
    if (!self.running)
        return;
    IOHIDManagerUnscheduleFromRunLoop(_manager, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    IOHIDManagerClose(_manager, kIOHIDOptionsTypeNone);
    CFRelease(_manager);
    _manager = NULL;
    [self.delegate HIDManagerDidStop:self];
    NSLog(@"Stopped HID manager.");
}

- (BOOL)running {
    return !!_manager;
}

- (void)setRunning:(BOOL)running {
    if (running)
        [self start];
    else
        [self stop];
}

- (NSArray *)criteria {
    return _criteria;
}

- (void)setCriteria:(NSArray *)criteria {
    if (!criteria)
        criteria = @[];
    if (![criteria isEqualToArray:_criteria]) {
        BOOL running = !!_manager;
        [self stop];
        _criteria = [criteria copy];
        if (running)
            [self start];
    }    
}

@end
