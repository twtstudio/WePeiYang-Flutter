//
//  umengStatisticsHandler.swift
//  Runner
//
//  Created by TwT on 2022/9/19.
//
import Flutter

extension Channel {
    func umengStatisticsHandler() -> FlutterMethodCallHandler {
        return { call, result in
            guard let app = UIApplication.shared.delegate as? AppDelegate else {
                return result(FlutterError(code: "NO_APP", message: "Runner is not ready", details: nil))
            }
            switch call.method {
            case "initCommon":
                return result(app.startAnalyticsIfAccepted())
            case "acceptPrivacy":
                app.acceptPrivacy()
                return result(app.startAnalyticsIfAccepted())
            default:
                // Flutter 路由观察器可能在展示隐私协议前就开始上报。
                guard app.analyticsStarted else { return result(nil) }
            }
            var dict: [String: Any] = [:]
            if let callDict = call.arguments {
                dict = callDict as? [String: Any] ?? [:]
            }
            switch call.method {
            case "onEvent":
                let event = dict["event"] as! String
                let maps = dict["map"] as! [String:Any]
                UMAnalyticsSwift.event(eventId: event, attributes: maps)
                print("onEvent: \(event); maps: \(maps.debugDescription)")
            case "onPageStart":
                let page = dict["page"] as! String
                UMAnalyticsSwift.beginLogPageView(pageName: page)
                print("onPageStart: \(page)")
            case "onPageEnd":
                let page = dict["page"] as! String
                UMAnalyticsSwift.endLogPageView(pageName: page)
                print("onPageEnd: \(page)")
            case "reportError":
                // TODO: 这里没有函数 就先不实现
                break
            case "onProfileSignIn":
                let userID = dict["userID"] as! String
                UMAnalyticsSwift.profileSignInWithPUID(puid: userID)
                print("onProfileSignIn: \(userID)")
            case "onProfileSignOff":
                UMAnalyticsSwift.profileSignOff()
                print("onProfileSignOff")
            default:
                return result(FlutterMethodNotImplemented)
            }
            result(nil)
        }
    }
}
