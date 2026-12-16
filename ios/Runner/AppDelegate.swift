import UIKit
import SwiftUI
import Flutter
import WidgetKit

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
        UMCommonSwift.setLogEnabled(bFlag: false)
        UMCommonSwift.initWithAppkey(appKey: "605440876ee47d382b8b74c3", channel: "App Store")

        // [ GTSDK ]：使用APPID/APPKEY/APPSECRENT启动个推
        GeTuiSdk.start(
            withAppId: KGTInfo.kGtAppId,
            appKey: KGTInfo.kGtAppKey,
            appSecret: KGTInfo.kGtAppSecret,
            delegate: self,
            launchingOptions: launchOptions
        )
        // [ GTSDK ]: 注册远程通知
        GeTuiSdk.registerRemoteNotification([.alert, .badge, .sound])

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        configureChannels(messenger: engineBridge.applicationRegistrar.messenger())
    }
}

class SceneDelegate: FlutterSceneDelegate {
    override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                        options connectionOptions: UIScene.ConnectionOptions) {
        super.scene(scene, willConnectTo: session, options: connectionOptions)
        GeTuiSdk.handleSceneWillConnect(with: connectionOptions)
        if let shortcut = connectionOptions.shortcutItem {
            // 冷启动时等待 Dart 注册快捷操作通道。
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.handleShortcutItem(shortcut)
            }
        }
    }

    override func sceneWillResignActive(_ scene: UIScene) {
        super.sceneWillResignActive(scene)
        Channel.reloadWidgetData()
    }

    override func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                              completionHandler: @escaping (Bool) -> Void) {
        completionHandler(handleShortcutItem(shortcutItem))
    }

    @discardableResult
    private func handleShortcutItem(_ shortcutItem: UIApplicationShortcutItem) -> Bool {
        guard let controller = window?.rootViewController as? FlutterViewController else {
            return false
        }
        let channelName = "com.twt.service/shortcutItem"
        let channel = FlutterMethodChannel(name: channelName, binaryMessenger: controller.binaryMessenger)
        // 向Flutter发送快捷操作标识
        channel.invokeMethod("onShortcutAction", arguments: shortcutItem.type)
        return true
    }
}
