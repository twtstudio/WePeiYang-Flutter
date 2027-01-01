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
    private let privacyVersion = 1
    private let privacyKey = "acceptedPrivacyVersion"
    private(set) var analyticsStarted = false
    private var hasStartedPush = false
    private var pendingLaunchOptions: [UIApplication.LaunchOptionsKey: Any]?
    private var pendingSceneOptions: UIScene.ConnectionOptions?
    private var registeredClientId: String?

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        pendingLaunchOptions = launchOptions
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func acceptPrivacy() {
        UserDefaults.standard.set(privacyVersion, forKey: privacyKey)
    }

    func startAnalyticsIfAccepted() -> Bool {
        guard UserDefaults.standard.integer(forKey: privacyKey) >= privacyVersion else { return false }
        if analyticsStarted { return true }
        UMCommonSwift.setLogEnabled(bFlag: false)
        UMCommonSwift.initWithAppkey(appKey: "605440876ee47d382b8b74c3", channel: "App Store")
        analyticsStarted = true
        return true
    }

    func startPush() {
        guard analyticsStarted else { return }
        // 离线时由个推自行重连，只有 SDK 已停止才需要再次启动。
        let firstStart = !hasStartedPush
        guard firstStart || GeTuiSdk.status() == .stoped else { return }
        hasStartedPush = true
        GeTuiSdk.start(
            withAppId: KGTInfo.kGtAppId,
            appKey: KGTInfo.kGtAppKey,
            appSecret: KGTInfo.kGtAppSecret,
            delegate: self,
            launchingOptions: pendingLaunchOptions
        )
        pendingLaunchOptions = nil
        if firstStart {
            GeTuiSdk.registerRemoteNotification([.alert, .badge, .sound])
        }
        if let options = pendingSceneOptions {
            GeTuiSdk.handleSceneWillConnect(with: options)
            pendingSceneOptions = nil
        }
    }

    func currentClientId() -> String? {
        guard hasStartedPush else { return nil }
        let cid = GeTuiSdk.clientId()
        if !cid.isEmpty { registeredClientId = cid }
        return registeredClientId
    }

    // 注册和重新上线时通知 Flutter，已成功的重复绑定由 Flutter 跳过。
    func notifyClientId(_ clientId: String? = nil) {
        guard hasStartedPush, let cid = clientId ?? currentClientId(), !cid.isEmpty else { return }
        registeredClientId = cid
        getChannel(type: .pushClientId)?.channel.invokeMethod("onClientId", arguments: cid)
    }

    func handlePushScene(_ options: UIScene.ConnectionOptions) {
        if hasStartedPush {
            GeTuiSdk.handleSceneWillConnect(with: options)
        } else if options.notificationResponse != nil {
            pendingSceneOptions = options
        }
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
        (UIApplication.shared.delegate as? AppDelegate)?.handlePushScene(connectionOptions)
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
