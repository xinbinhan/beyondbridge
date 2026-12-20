#ifndef BEYONDBRIDGE_MAC_VDD_H
#define BEYONDBRIDGE_MAC_VDD_H

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Public CoreGraphics screenshot API retained by macOS 13; returns null when unavailable or denied.
CGImageRef _Nullable BeyondBridgeCopyLegacyDisplayImage(CGDirectDisplayID displayID) CF_RETURNS_RETAINED;


/// Snapshot of the active mode and logical bounds for a macOS CGVirtualDisplay.
@interface BeyondBridgeMacVDDModeSnapshot : NSObject
@property (nonatomic, readonly) CGDirectDisplayID displayID;
@property (nonatomic, readonly) CGRect boundsPts;
@property (nonatomic, readonly) NSUInteger logicalWidth;
@property (nonatomic, readonly) NSUInteger logicalHeight;
@property (nonatomic, readonly) NSUInteger pixelWidth;
@property (nonatomic, readonly) NSUInteger pixelHeight;
@property (nonatomic, readonly) double refreshRate;
- (instancetype)initWithDisplayID:(CGDirectDisplayID)displayID
                       boundsPts:(CGRect)boundsPts
                    logicalWidth:(NSUInteger)logicalWidth
                   logicalHeight:(NSUInteger)logicalHeight
                      pixelWidth:(NSUInteger)pixelWidth
                     pixelHeight:(NSUInteger)pixelHeight
                     refreshRate:(double)refreshRate;
- (BOOL)matchesLogicalWidth:(NSUInteger)width height:(NSUInteger)height hiDPI:(BOOL)hiDPI
    NS_SWIFT_NAME(matches(logicalWidth:height:hiDPI:));
@end

/// Saved origin for restoring physical displays when a virtual display session ends.
@interface BeyondBridgeMacDisplayOriginEntry : NSObject
@property (nonatomic) CGDirectDisplayID displayID;
@property (nonatomic) int32_t x;
@property (nonatomic) int32_t y;
- (instancetype)initWithDisplayID:(CGDirectDisplayID)displayID x:(int32_t)x y:(int32_t)y;
@end

/// ARC Objective-C bridge managing CoreGraphics CGVirtualDisplay without header coupling.
@interface BeyondBridgeMacVirtualDisplayBridge : NSObject

@property (nonatomic, readonly) CGDirectDisplayID displayID;
@property (nonatomic, readonly) BOOL isActive;

+ (BOOL)isRuntimeAvailable;

- (nullable instancetype)initWithName:(NSString *)name
                            vendorID:(uint32_t)vendorID
                           productID:(uint32_t)productID
                           serialNum:(uint32_t)serialNum
                       maxPixelWidth:(uint32_t)maxPixelWidth
                      maxPixelHeight:(uint32_t)maxPixelHeight
                  terminationHandler:(nullable void (^)(void))terminationHandler;

- (BOOL)applyLogicalWidth:(uint32_t)logicalWidth
            logicalHeight:(uint32_t)logicalHeight
              refreshRate:(double)refreshRate
                    hiDPI:(BOOL)hiDPI
             outSnapshot:(BeyondBridgeMacVDDModeSnapshot *_Nullable *_Nullable)outSnapshot;

- (nullable BeyondBridgeMacVDDModeSnapshot *)currentSnapshot;

- (void)invalidate;

+ (BOOL)applyDisplayOrigins:(NSArray<BeyondBridgeMacDisplayOriginEntry *> *)entries;

+ (BOOL)isDisplayInMirrorSet:(CGDirectDisplayID)displayID;

@end

NS_ASSUME_NONNULL_END

#endif
