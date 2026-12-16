#import <Flutter/Flutter.h>
#import <Flutter/FlutterSceneDelegate.h>
#import <GTSDK/GeTuiSdk.h>
#import "WPYReservedRegionsView.h"

@interface WPYSceneDelegate : FlutterSceneDelegate <FlutterStreamHandler>
@end

@implementation WPYSceneDelegate {
    FlutterEventChannel *_regionsChannel;
    WPYReservedRegionsView *_regionsView;
    FlutterMethodChannel *_shortcutChannel;
}

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)options {
    [super scene:scene willConnectToSession:session options:options];
    [GeTuiSdk handleSceneWillConnectWithOptions:options];
    FlutterViewController *controller = (FlutterViewController *)self.window.rootViewController;
    if (![controller isKindOfClass:FlutterViewController.class] || !controller.binaryMessenger) return;
    _regionsChannel = [FlutterEventChannel eventChannelWithName:@"com.twt.service/reserved_regions"
                                              binaryMessenger:controller.binaryMessenger];
    [_regionsChannel setStreamHandler:self];

    _shortcutChannel = [FlutterMethodChannel methodChannelWithName:@"com.twt.service/shortcutItem"
                                                   binaryMessenger:controller.binaryMessenger];
    if (options.shortcutItem) {
        [_shortcutChannel invokeMethod:@"onShortcutAction" arguments:options.shortcutItem.type];
    }
}

- (FlutterError *)onListenWithArguments:(id)arguments eventSink:(FlutterEventSink)events {
    // Dart subscribes once its engine is running. Reading .view during scene
    // connection would force Flutter's first viewDidLoad before UIKit is ready.
    UIView *host = self.window.rootViewController.viewIfLoaded ?: self.window;
    if (!host) {
        return [FlutterError errorWithCode:@"no_window" message:@"Scene window is unavailable" details:nil];
    }
    if (!_regionsView) {
        _regionsView = [[WPYReservedRegionsView alloc] initWithFrame:host.bounds];
        [host addSubview:_regionsView];
    }
    _regionsView.onChange = ^(NSDictionary *geometry) { events(geometry); };
    return nil;
}

- (FlutterError *)onCancelWithArguments:(id)arguments {
    _regionsView.onChange = nil;
    [_regionsView removeFromSuperview];
    _regionsView = nil;
    return nil;
}

- (void)windowScene:(UIWindowScene *)windowScene performActionForShortcutItem:(UIApplicationShortcutItem *)item
  completionHandler:(void (^)(BOOL))completionHandler {
    if ([item.type isEqualToString:@"com.twt.service.qr"] || [item.type isEqualToString:@"com.twt.service.courses"]) {
        [_shortcutChannel invokeMethod:@"onShortcutAction" arguments:item.type];
        completionHandler(_shortcutChannel != nil);
    } else {
        [super windowScene:windowScene performActionForShortcutItem:item completionHandler:completionHandler];
    }
}

- (void)sceneDidDisconnect:(UIScene *)scene {
    [_regionsChannel setStreamHandler:nil];
    _regionsView.onChange = nil;
    [_regionsView removeFromSuperview];
    _regionsView = nil;
    _regionsChannel = nil;
    _shortcutChannel = nil;
    [super sceneDidDisconnect:scene];
}
@end
