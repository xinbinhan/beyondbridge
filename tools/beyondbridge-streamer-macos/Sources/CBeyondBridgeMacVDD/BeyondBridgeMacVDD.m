#import "BeyondBridgeMacVDD.h"

#import <AppKit/AppKit.h>
#import <math.h>
#import <stdio.h>
#import <objc/runtime.h>
#import <dlfcn.h>

// An empty worker run loop can return immediately. WindowServer still needs
// real elapsed time to publish the virtual display's modes and desktop bounds.
static void BeyondBridgeWaitForDisplayUpdate(void) {
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.04, false);
    NSTimeInterval remaining = 0.04 - (NSProcessInfo.processInfo.systemUptime - start);
    if (remaining > 0) [NSThread sleepForTimeInterval:remaining];
}

CGImageRef BeyondBridgeCopyLegacyDisplayImage(CGDirectDisplayID displayID) {
    // Never change TCC state or use this deprecated API on newer systems.
    if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 13 ||
        !CGPreflightScreenCaptureAccess() || !CGDisplayIsActive(displayID)) return NULL;
    typedef CGImageRef (*CopyImageFunction)(CGDirectDisplayID);
    CopyImageFunction copyImage = (CopyImageFunction)dlsym(RTLD_DEFAULT, "CGDisplayCreateImage");
    return copyImage ? copyImage(displayID) : NULL;
}

@protocol BeyondBridgeCGVirtualDisplayDescProto <NSObject>
- (void)setVendorID:(uint32_t)v;
- (void)setProductID:(uint32_t)v;
- (void)setSerialNum:(uint32_t)v;
- (void)setName:(NSString *)name;
- (void)setMaxPixelsWide:(uint32_t)v;
- (void)setMaxPixelsHigh:(uint32_t)v;
- (void)setSizeInMillimeters:(CGSize)size;
- (void)setRedPrimary:(CGPoint)pt;
- (void)setGreenPrimary:(CGPoint)pt;
- (void)setBluePrimary:(CGPoint)pt;
- (void)setWhitePoint:(CGPoint)pt;
- (void)setQueue:(dispatch_queue_t)queue;
- (void)setTerminationHandler:(void (^)(id, id))handler;
@end

@protocol BeyondBridgeCGVirtualDisplayModeProto <NSObject>
- (instancetype)initWithWidth:(uint32_t)width height:(uint32_t)height refreshRate:(double)refreshRate;
@end

@protocol BeyondBridgeCGVirtualDisplaySettingsProto <NSObject>
- (void)setHiDPI:(uint32_t)hiDPI;
- (void)setModes:(NSArray *)modes;
@end

@protocol BeyondBridgeCGVirtualDisplayProto <NSObject>
@property (readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@end

@implementation BeyondBridgeMacVDDModeSnapshot
- (BOOL)matchesLogicalWidth:(NSUInteger)width height:(NSUInteger)height hiDPI:(BOOL)hiDPI {
    NSUInteger factor = hiDPI ? 2U : 1U;
    return self.displayID != 0 && width > 0 && height > 0
        && self.logicalWidth == width && self.logicalHeight == height
        && self.pixelWidth == width * factor && self.pixelHeight == height * factor
        && fabs(self.boundsPts.size.width - (double)width) < 0.5
        && fabs(self.boundsPts.size.height - (double)height) < 0.5;
}

- (instancetype)initWithDisplayID:(CGDirectDisplayID)displayID
                        boundsPts:(CGRect)boundsPts
                     logicalWidth:(NSUInteger)logicalWidth
                    logicalHeight:(NSUInteger)logicalHeight
                       pixelWidth:(NSUInteger)pixelWidth
                      pixelHeight:(NSUInteger)pixelHeight
                      refreshRate:(double)refreshRate {
    self = [super init];
    if (self) {
        _displayID = displayID;
        _boundsPts = boundsPts;
        _logicalWidth = logicalWidth;
        _logicalHeight = logicalHeight;
        _pixelWidth = pixelWidth;
        _pixelHeight = pixelHeight;
        _refreshRate = refreshRate;
    }
    return self;
}
@end

@implementation BeyondBridgeMacDisplayOriginEntry
- (instancetype)initWithDisplayID:(CGDirectDisplayID)displayID x:(int32_t)x y:(int32_t)y {
    self = [super init];
    if (self) {
        _displayID = displayID;
        _x = x;
        _y = y;
    }
    return self;
}
@end

@interface BeyondBridgeMacVirtualDisplayBridge ()
@property (nonatomic, strong, nullable) id<BeyondBridgeCGVirtualDisplayProto> virtualDisplay;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, copy, nullable) void (^terminationHandler)(void);
@property (nonatomic, assign) CGDirectDisplayID cachedDisplayID;
@end

@implementation BeyondBridgeMacVirtualDisplayBridge

+ (BOOL)isRuntimeAvailable {
    return NSClassFromString(@"CGVirtualDisplay") != Nil
        && NSClassFromString(@"CGVirtualDisplayDescriptor") != Nil
        && NSClassFromString(@"CGVirtualDisplayMode") != Nil
        && NSClassFromString(@"CGVirtualDisplaySettings") != Nil;
}

- (CGDirectDisplayID)displayID {
    if (self.virtualDisplay) {
        return [self.virtualDisplay displayID];
    }
    return 0;
}

- (BOOL)isActive {
    CGDirectDisplayID did = [self displayID];
    return did != 0 && CGDisplayIsActive(did);
}

- (nullable instancetype)initWithName:(NSString *)name
                            vendorID:(uint32_t)vendorID
                           productID:(uint32_t)productID
                           serialNum:(uint32_t)serialNum
                       maxPixelWidth:(uint32_t)maxPixelWidth
                      maxPixelHeight:(uint32_t)maxPixelHeight
                  terminationHandler:(nullable void (^)(void))terminationHandler {
    if (![BeyondBridgeMacVirtualDisplayBridge isRuntimeAvailable]) {
        return nil;
    }
    self = [super init];
    if (!self) {
        return nil;
    }

    _queue = dispatch_queue_create("com.beyondbridge.mac.virtualdisplay", DISPATCH_QUEUE_SERIAL);
    _terminationHandler = [terminationHandler copy];

    Class descCls = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class dispCls = NSClassFromString(@"CGVirtualDisplay");
    id<BeyondBridgeCGVirtualDisplayDescProto> desc = [[descCls alloc] init];
    if (!desc) {
        return nil;
    }

    [desc setVendorID:vendorID];
    [desc setProductID:productID];
    [desc setSerialNum:serialNum];
    [desc setName:name];
    [desc setMaxPixelsWide:maxPixelWidth];
    [desc setMaxPixelsHigh:maxPixelHeight];
    // Give realistic 24-inch millimeter dimensions so macOS font smoothing & CursorTracker behave naturally.
    [desc setSizeInMillimeters:CGSizeMake(530.0, 330.0)];
    [desc setRedPrimary:CGPointMake(0.64, 0.33)];
    [desc setGreenPrimary:CGPointMake(0.30, 0.60)];
    [desc setBluePrimary:CGPointMake(0.15, 0.06)];
    [desc setWhitePoint:CGPointMake(0.3127, 0.3290)];
    [desc setQueue:_queue];

    __weak typeof(self) weakSelf = self;
    [desc setTerminationHandler:^(id _disp, id _err) {
        void (^cb)(void) = weakSelf.terminationHandler;
        if (cb) {
            cb();
        }
    }];

    id<BeyondBridgeCGVirtualDisplayProto> vd = [[dispCls alloc] initWithDescriptor:desc];
    if (!vd || [vd displayID] == 0) {
        return nil;
    }
    _virtualDisplay = vd;
    _cachedDisplayID = [vd displayID];
    return self;
}

- (void)dealloc {
    [self invalidate];
}

- (BOOL)applyLogicalWidth:(uint32_t)logicalWidth
            logicalHeight:(uint32_t)logicalHeight
              refreshRate:(double)refreshRate
                    hiDPI:(BOOL)hiDPI
             outSnapshot:(BeyondBridgeMacVDDModeSnapshot *_Nullable *_Nullable)outSnapshot {
    id<BeyondBridgeCGVirtualDisplayProto> vd = self.virtualDisplay;
    if (!vd) {
        return NO;
    }
    Class modeCls = NSClassFromString(@"CGVirtualDisplayMode");
    Class settingsCls = NSClassFromString(@"CGVirtualDisplaySettings");
    if (!modeCls || !settingsCls) {
        return NO;
    }

    double safeFPS = (refreshRate >= 15.0 && refreshRate <= 120.0) ? refreshRate : 60.0;
    id<BeyondBridgeCGVirtualDisplayModeProto> primaryMode = [[modeCls alloc] initWithWidth:logicalWidth
                                                                           height:logicalHeight
                                                                      refreshRate:safeFPS];
    if (!primaryMode) {
        return NO;
    }

    id<BeyondBridgeCGVirtualDisplaySettingsProto> settings = [[settingsCls alloc] init];
    if (!settings) {
        return NO;
    }
    [settings setHiDPI:(hiDPI ? 1U : 0U)];
    [settings setModes:@[ primaryMode ]];

    BOOL applied = [vd applySettings:settings];
    fprintf(stderr, "[display-mode] apply settings display=%u logical=%ux%u hidpi=%d fps=%.0f applied=%d mainThread=%d active=%d\n",
        [vd displayID], logicalWidth, logicalHeight, hiDPI, safeFPS, applied,
        [NSThread isMainThread], CGDisplayIsActive([vd displayID]));
    if (!applied) return NO;

    CGDirectDisplayID did = [vd displayID];
    if (did == 0) {
        return NO;
    }

    // applySettings exposes modes asynchronously. Never choose a merely nearby
    // mode or declare success before both the mode and desktop point bounds agree.
    NSUInteger targetPixW = hiDPI ? (NSUInteger)logicalWidth * 2U : logicalWidth;
    NSUInteger targetPixH = hiDPI ? (NSUInteger)logicalHeight * 2U : logicalHeight;
    NSDictionary *opts = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES };
    if (outSnapshot) *outSnapshot = nil;
    NSTimeInterval modeStart = NSProcessInfo.processInfo.systemUptime;
    for (int retry = 0; retry < 3; retry++) {
        CGDisplayModeRef best = NULL;
        for (int poll = 0; poll < 25 && !best; poll++) {
            BeyondBridgeWaitForDisplayUpdate();
            CFArrayRef modes = CGDisplayCopyAllDisplayModes(did, (__bridge CFDictionaryRef)opts);
            double bestRefreshDelta = INFINITY;
            if (modes && CGDisplayIsActive(did)) {
                for (CFIndex idx = 0; idx < CFArrayGetCount(modes); idx++) {
                    CGDisplayModeRef mode = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, idx);
                    if (CGDisplayModeGetWidth(mode) != logicalWidth
                        || CGDisplayModeGetHeight(mode) != logicalHeight
                        || CGDisplayModeGetPixelWidth(mode) != targetPixW
                        || CGDisplayModeGetPixelHeight(mode) != targetPixH) continue;
                    double delta = fabs(CGDisplayModeGetRefreshRate(mode) - safeFPS);
                    if (!best || delta < bestRefreshDelta) {
                        if (best) CFRelease(best);
                        best = (CGDisplayModeRef)CFRetain(mode);
                        bestRefreshDelta = delta;
                    }
                }
            }
            if (modes) CFRelease(modes);
        }
        if (!best) {
            fprintf(stderr, "[display-mode] virtual mode table not ready display=%u logical=%ux%u retry=%d elapsed=%.2fs active=%d\n",
                    did, logicalWidth, logicalHeight, retry + 1,
                    NSProcessInfo.processInfo.systemUptime - modeStart, CGDisplayIsActive(did));
            continue;
        }
        double expectedRefreshRate = CGDisplayModeGetRefreshRate(best);
        BeyondBridgeMacVDDModeSnapshot *current = [self currentSnapshot];
        BOOL alreadyMatches = [current matchesLogicalWidth:logicalWidth height:logicalHeight hiDPI:hiDPI]
            && (expectedRefreshRate <= 0 || fabs(current.refreshRate - expectedRefreshRate) < 0.5);
        CGError result = kCGErrorSuccess;
        if (!alreadyMatches) {
            __block CGError commitResult = kCGErrorSuccess;
            void (^commit)(void) = ^{
                CGDisplayConfigRef cfg = NULL;
                commitResult = CGBeginDisplayConfiguration(&cfg);
                if (commitResult == kCGErrorSuccess && cfg) {
                    commitResult = CGConfigureDisplayWithDisplayMode(cfg, did, best, NULL);
                    if (commitResult == kCGErrorSuccess) {
                        commitResult = CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession);
                    } else { CGCancelDisplayConfiguration(cfg); }
                } else if (commitResult == kCGErrorSuccess) { commitResult = kCGErrorFailure; }
            };
            if ([NSThread isMainThread]) commit();
            else dispatch_sync(dispatch_get_main_queue(), commit);
            result = commitResult;
        }
        CFRelease(best);
        if (result != kCGErrorSuccess) {
            fprintf(stderr, "[display-mode] virtual mode commit failed display=%u error=%d retry=%d\n",
                    did, result, retry + 1);
            continue;
        }
        int stableSamples = 0;
        for (int poll = 0; poll < 25; poll++) {
            BeyondBridgeWaitForDisplayUpdate();
            BeyondBridgeMacVDDModeSnapshot *snapshot = [self currentSnapshot];
            if ([snapshot matchesLogicalWidth:logicalWidth height:logicalHeight hiDPI:hiDPI]
                && (expectedRefreshRate <= 0 || fabs(snapshot.refreshRate - expectedRefreshRate) < 0.5)) {
                if (++stableSamples >= 3) {
                    if (outSnapshot) *outSnapshot = snapshot;
                    fprintf(stdout, "[display-mode] virtual mode verified display=%u logical=%ux%u backing=%lux%lu bounds=%.0fx%.0f retry=%d\n",
                            did, logicalWidth, logicalHeight,
                            (unsigned long)snapshot.pixelWidth, (unsigned long)snapshot.pixelHeight,
                            snapshot.boundsPts.size.width, snapshot.boundsPts.size.height, retry + 1);
                    fflush(stdout);
                    return YES;
                }
            } else {
                stableSamples = 0;
            }
        }
        BeyondBridgeMacVDDModeSnapshot *observed = [self currentSnapshot];
        fprintf(stderr, "[display-mode] virtual mode unsettled display=%u requested=%ux%u actual=%lux%lu bounds=%.0fx%.0f retry=%d\n",
                did, logicalWidth, logicalHeight,
                (unsigned long)observed.logicalWidth, (unsigned long)observed.logicalHeight,
                observed.boundsPts.size.width, observed.boundsPts.size.height, retry + 1);
    }
    fflush(stderr);
    return NO;
}

- (nullable BeyondBridgeMacVDDModeSnapshot *)currentSnapshot {
    CGDirectDisplayID did = [self displayID];
    if (did == 0 || !CGDisplayIsActive(did)) {
        return nil;
    }
    CGRect bounds = CGDisplayBounds(did);
    CGDisplayModeRef cur = CGDisplayCopyDisplayMode(did);
    NSUInteger lw = cur ? CGDisplayModeGetWidth(cur) : (NSUInteger)llround(bounds.size.width);
    NSUInteger lh = cur ? CGDisplayModeGetHeight(cur) : (NSUInteger)llround(bounds.size.height);
    NSUInteger pw = cur ? CGDisplayModeGetPixelWidth(cur) : lw;
    NSUInteger ph = cur ? CGDisplayModeGetPixelHeight(cur) : lh;
    double rr = cur ? CGDisplayModeGetRefreshRate(cur) : 60.0;
    if (cur) {
        CFRelease(cur);
    }
    return [[BeyondBridgeMacVDDModeSnapshot alloc] initWithDisplayID:did
                                                  boundsPts:bounds
                                               logicalWidth:lw
                                              logicalHeight:lh
                                                 pixelWidth:pw
                                                pixelHeight:ph
                                                refreshRate:rr];
}

- (void)invalidate {
    if (!self.virtualDisplay && self.cachedDisplayID == 0) return;
    if (![NSThread isMainThread]) {
        // Synchronous dispatch also supports calls from dealloc without retaining self.
        __unsafe_unretained BeyondBridgeMacVirtualDisplayBridge *bridge = self;
        dispatch_sync(dispatch_get_main_queue(), ^{ [bridge invalidate]; });
        return;
    }
    CGDirectDisplayID oldID = self.cachedDisplayID;
    self.terminationHandler = nil;
    self.virtualDisplay = nil;
    self.cachedDisplayID = 0;

    if (oldID != 0) {
        for (int attempt = 0; attempt < 20; attempt++) {
            if (!CGDisplayIsActive(oldID) && !CGDisplayIsOnline(oldID)) {
                break;
            }
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        }
    }
}

+ (BOOL)isDisplayInMirrorSet:(CGDirectDisplayID)displayID {
    if (displayID == 0) {
        return NO;
    }
    return CGDisplayIsInMirrorSet(displayID) != 0;
}

+ (BOOL)applyDisplayOrigins:(NSArray<BeyondBridgeMacDisplayOriginEntry *> *)entries {
    if (![NSThread isMainThread]) {
        __block BOOL result = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{ result = [self applyDisplayOrigins:entries]; });
        return result;
    }
    if (entries.count == 0) {
        return YES;
    }
    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) != kCGErrorSuccess || !cfg) {
        return NO;
    }
    BOOL anyConfigured = NO;
    for (BeyondBridgeMacDisplayOriginEntry *entry in entries) {
        if (entry.displayID == 0) {
            continue;
        }
        if (!CGDisplayIsOnline(entry.displayID) && !CGDisplayIsActive(entry.displayID)) {
            continue;
        }
        // Always disable implicit/cached display mirroring so virtual and physical displays
        // never show duplicated/scaled desktops that cross-react to pointer events.
        CGConfigureDisplayMirrorOfDisplay(cfg, entry.displayID, kCGNullDirectDisplay);
        CGConfigureDisplayOrigin(cfg, entry.displayID, entry.x, entry.y);
        anyConfigured = YES;
    }
    if (!anyConfigured) {
        CGCancelDisplayConfiguration(cfg);
        return NO;
    }
    CGError err = CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession);
    if (err != kCGErrorSuccess) {
        CGCancelDisplayConfiguration(cfg);
        return NO;
    }
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.08, false);
    return YES;
}

@end
