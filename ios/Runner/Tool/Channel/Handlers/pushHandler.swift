//
//  pushHandler.swift
//  Runner
//
//  Created by TwT on 2022/9/19.
//
import Flutter

extension Channel {
    func pushSettingHandler() -> FlutterMethodCallHandler {
        return { call, result in
            guard let app = UIApplication.shared.delegate as? AppDelegate else {
                return result(nil)
            }
            switch call.method {
            case "initGeTuiSdk":
                app.startPush()
                result(app.currentClientId())
            case "getCid":
                result(app.currentClientId())
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }
}
