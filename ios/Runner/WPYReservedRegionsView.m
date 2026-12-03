#import "WPYReservedRegionsView.h"
#import <sys/utsname.h>

NSString *WPYDeviceModelIdentifier(void) {
    static NSString *identifier;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
#if TARGET_OS_SIMULATOR
        identifier = NSProcessInfo.processInfo.environment[@"SIMULATOR_MODEL_IDENTIFIER"];
#else
        struct utsname info;
        if (uname(&info) == 0) identifier = [NSString stringWithUTF8String:info.machine];
#endif
    });
    return identifier ?: @"";
}

@implementation WPYReservedRegionsView {
    NSDictionary *_lastGeometry;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.userInteractionEnabled = NO;
        self.accessibilityElementsHidden = YES;
    }
    return self;
}

- (void)setOnChange:(void (^)(NSDictionary *))onChange {
    _onChange = [onChange copy];
    _lastGeometry = nil;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.window == nil || _onChange == nil) return;

    id verticalEdge = NSNull.null;
    NSMutableArray *regions = [NSMutableArray array];
    // Earlier SDKs can still build the app. Read inside a tracked UIKit layout pass
    // so a change of pose or camera activity can update Flutter at the same size.
#if __has_include(<UIKit/UIViewReservedRegion.h>)
    if (@available(iOS 27.1, *)) {
        UIVerticalBarEdge edge = self.traitCollection.verticalBarEdge;
        if (edge == UIVerticalBarEdgeLeading || edge == UIVerticalBarEdgeTrailing) {
            BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
            verticalEdge = ((edge == UIVerticalBarEdgeLeading) != rtl) ? @"left" : @"right";
        }
        [self appendRegionsOfKind:UIViewReservedRegionKind.divisionRegionKind name:@"division" to:regions];
        [self appendRegionsOfKind:UIViewReservedRegionKind.occlusionRegionKind name:@"occlusion" to:regions];
    }
#endif
    NSDictionary *geometry = @{
        @"width": @(CGRectGetWidth(self.bounds)), @"height": @(CGRectGetHeight(self.bounds)),
        @"isIPhoneDuo": @([WPYDeviceModelIdentifier() isEqualToString:@"iPhone19,4"]),
        @"verticalEdge": verticalEdge, @"regions": regions,
    };
    if (![_lastGeometry isEqual:geometry]) {
        _lastGeometry = geometry;
        _onChange(geometry);
    }
}

#if __has_include(<UIKit/UIViewReservedRegion.h>)
- (void)appendRegionsOfKind:(UIViewReservedRegionKind *)kind
                       name:(NSString *)name
                         to:(NSMutableArray *)regions API_AVAILABLE(ios(27.1)) {
    for (UIViewReservedRegion *region in [self reservedRegionsOfKind:kind]) {
        // UIKit includes interaction margins and may return a partially visible frame.
        CGRect frame = CGRectIntersection(self.bounds, region.frame);
        if (CGRectIsNull(frame)) continue;
        [regions addObject:@{
            @"kind": name, @"left": @(CGRectGetMinX(frame)), @"top": @(CGRectGetMinY(frame)),
            @"right": @(CGRectGetMaxX(frame)), @"bottom": @(CGRectGetMaxY(frame)),
        }];
    }
}
#endif

@end
