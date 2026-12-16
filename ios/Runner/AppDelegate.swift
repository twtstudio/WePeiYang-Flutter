import UIKit
import Flutter

fileprivate struct KGTInfo {
    static let kGtAppId = "43HGFmIKsnAmjrjDLr60X4"
    static let kGtAppKey = "lMfDbXITSXALHE5EtfZv6A"
    static let kGtAppSecret = "kyL4r0PNpG9xnSEUO1omn5"
}

@main
@objc
class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, GeTuiSdkDelegate {
    var flutterChannels: [WChannel] = []

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // 友盟sdk
        UMCommonLogSwift.setUpUMCommonLogManager()
        // 是否打开日志
        UMCommonSwift.setLogEnabled(bFlag: false)
        UMCommonSwift.initWithAppkey(appKey: "605440876ee47d382b8b74c3", channel: "App Store")

        // [ GTSDK ]：使用APPID/APPKEY/APPSECRENT启动个推
        GeTuiSdk.start(withAppId: KGTInfo.kGtAppId, appKey: KGTInfo.kGtAppKey, appSecret: KGTInfo.kGtAppSecret, delegate: self, launchingOptions: launchOptions)
        // [ GTSDK ]: 注册远程通知
        GeTuiSdk.registerRemoteNotification([.alert, .badge, .sound])

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshWidgets(_:)),
            name: UIScene.willDeactivateNotification,
            object: nil
        )
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WPYNativeChannels")
        registrar?.register(WPYGlassTabBarFactory(messenger: engineBridge.applicationRegistrar.messenger()),
                            withId: "com.twt.service/glass-tabs")
        configureChannels(messenger: engineBridge.applicationRegistrar.messenger()) {
            if let screen = registrar?.viewController?.viewIfLoaded?.window?.windowScene?.screen {
                return screen
            }
            if #available(iOS 27.0, *) { return nil }
            return UIScreen.main
        }
    }

    @objc private func refreshWidgets(_ notification: Notification) {
        Channel.reloadWidgetData()
    }
}
