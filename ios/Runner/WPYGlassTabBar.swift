import Flutter
import UIKit

final class WPYGlassTabBarFactory: NSObject, FlutterPlatformViewFactory {
    private let messenger: FlutterBinaryMessenger

    init(messenger: FlutterBinaryMessenger) {
        self.messenger = messenger
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
                arguments args: Any?) -> FlutterPlatformView {
        WPYGlassTabBar(frame: frame, id: viewId, arguments: args, messenger: messenger)
    }
}

private final class WPYGlassTabBar: NSObject, FlutterPlatformView {
    private let surface: UIVisualEffectView
    private let buttons = UIStackView()
    private let channel: FlutterMethodChannel
    private var tabIDs: [String] = []
    private let symbols = ["home": "house.fill", "feedback": "globe.asia.australia.fill",
                           "ai": "sparkles", "profile": "person.fill"]

    init(frame: CGRect, id: Int64, arguments: Any?, messenger: FlutterBinaryMessenger) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let effect = UIGlassEffect(style: .regular)
            effect.isInteractive = true
            surface = UIVisualEffectView(effect: effect)
            surface.cornerConfiguration = .capsule()
        } else {
            surface = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        }
        #else
        surface = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        #endif
        channel = FlutterMethodChannel(name: "com.twt.service/glass-tabs/\(id)", binaryMessenger: messenger)
        super.init()
        surface.frame = frame
        surface.layer.cornerRadius = 28
        surface.layer.cornerCurve = .continuous
        buttons.axis = .vertical
        buttons.distribution = .fillEqually
        buttons.translatesAutoresizingMaskIntoConstraints = false
        surface.contentView.addSubview(buttons)
        NSLayoutConstraint.activate([
            buttons.leadingAnchor.constraint(equalTo: surface.contentView.leadingAnchor, constant: 6),
            buttons.trailingAnchor.constraint(equalTo: surface.contentView.trailingAnchor, constant: -6),
            buttons.topAnchor.constraint(equalTo: surface.contentView.topAnchor, constant: 6),
            buttons.bottomAnchor.constraint(equalTo: surface.contentView.bottomAnchor, constant: -6)
        ])
        configure(arguments)
        channel.setMethodCallHandler { [weak self] call, result in
            guard call.method == "configure" else { result(FlutterMethodNotImplemented); return }
            self?.configure(call.arguments)
            result(nil)
        }
    }

    func view() -> UIView { surface }

    private func configure(_ arguments: Any?) {
        guard let args = arguments as? [String: Any],
              let ids = args["ids"] as? [String], let labels = args["labels"] as? [String],
              ids.count == labels.count, let selected = args["selected"] as? String,
              let color = args["tint"] as? NSNumber else { return }
        let rgb = color.uint32Value
        let tint = UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        surface.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
        if ids != tabIDs {
            buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
            tabIDs = ids
            for id in ids {
                let button = UIButton(type: .system)
                button.setImage(UIImage(systemName: symbols[id] ?? "circle",
                                        withConfiguration: UIImage.SymbolConfiguration(pointSize: 21, weight: .semibold)),
                                for: .normal)
                button.layer.cornerRadius = 22
                button.accessibilityIdentifier = "wpy.tab." + id
                button.addAction(UIAction { [weak self] _ in
                    self?.channel.invokeMethod("select", arguments: id)
                }, for: .touchUpInside)
                buttons.addArrangedSubview(button)
            }
        }
        for (index, view) in buttons.arrangedSubviews.enumerated() {
            guard let button = view as? UIButton else { continue }
            let active = ids[index] == selected
            button.accessibilityLabel = labels[index]
            button.accessibilityTraits = active ? [.button, .selected] : [.button]
            button.tintColor = active ? tint : .secondaryLabel
            button.backgroundColor = active ? tint.withAlphaComponent(0.14) : .clear
        }
    }

    deinit { channel.setMethodCallHandler(nil) }
}
