#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *WPYDeviceModelIdentifier(void);

/// A non-interactive overlay matching the Flutter view's coordinate space.
@interface WPYReservedRegionsView : UIView
@property(nonatomic, copy, nullable) void (^onChange)(NSDictionary *geometry);
@end

NS_ASSUME_NONNULL_END
