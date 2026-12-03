import Flutter
import UIKit

extension Channel {
    func deviceInfoHandler(currentScreen: @escaping () -> UIScreen?) -> FlutterMethodCallHandler {
        return { call, result in
            switch call.method {
            case "getDeviceInfo":
                let device = UIDevice.current
                let screen = currentScreen()

                let physicalMemory = ProcessInfo.processInfo.physicalMemory
                let ramGB = Double(physicalMemory) / 1_073_741_824.0

                device.isBatteryMonitoringEnabled = true

                result([
                    "manufacturer": "Apple",
                    "brand": "Apple",
                    "model": device.model,
                    "display": "\(device.systemName) \(device.systemVersion)",
                    "versionRelease": device.systemVersion,
                    "sdkInt": "0",
                    "incremental": "",
                    "fingerprint": device.identifierForVendor?.uuidString ?? "unknown",
                    "hardware": device.model,
                    "type": "",
                    "tags": "",
                    "buildTime": "0",
                    "supportedAbis": "",
                    "miuiVersion": "",
                    "hyperosVersion": "",
                    "serial": "",
                    "deviceName": device.name,
                    "idiom": device.userInterfaceIdiom == .phone ? "iPhone" : "iPad",
                    "modelIdentifier": WPYDeviceModelIdentifier(),
                    "ram": [
                        "totalRam": String(format: "%.1f", ramGB),
                        "availRam": "",
                        "lowMemory": "false",
                    ],
                    "storage": [
                        "storageTotal": "",
                        "storageAvail": "",
                    ],
                    "battery": [
                        "batteryPct": String(format: "%.0f", device.batteryLevel * 100),
                    ],
                    "density": [
                        "densityDpi": 0,
                        "density": screen?.nativeScale ?? 1,
                        "scaledDensity": screen?.scale ?? 1,
                        "refreshRate": 0,
                    ],
                ])
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }
}
