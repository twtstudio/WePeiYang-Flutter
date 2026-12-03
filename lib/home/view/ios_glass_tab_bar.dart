import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// UIKit owns the glass, buttons and VoiceOver. Flutter owns tab selection.
class IosGlassTabBar extends StatefulWidget {
  const IosGlassTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.tint,
    required this.brightness,
    required this.onSelect,
  });

  // Insertion order matches the TabController.
  final Map<String, String> tabs;
  final String selected;
  final Color tint;
  final Brightness brightness;
  final ValueChanged<String> onSelect;

  @override
  State<IosGlassTabBar> createState() => _IosGlassTabBarState();
}

class _IosGlassTabBarState extends State<IosGlassTabBar> {
  static const _viewType = 'com.twt.service/glass-tabs';
  MethodChannel? _channel;

  Map<String, Object> get _configuration => {
        'ids': widget.tabs.keys.toList(),
        'labels': widget.tabs.values.toList(),
        'selected': widget.selected,
        'tint': widget.tint.toARGB32(),
        'dark': widget.brightness == Brightness.dark,
      };

  void _created(int id) {
    if (!mounted) return;
    final channel = _channel = MethodChannel('$_viewType/$id');
    channel.setMethodCallHandler((call) async {
      if (call.method == 'select' && widget.tabs.containsKey(call.arguments)) {
        widget.onSelect(call.arguments as String);
      }
    });
    // Selection can change while iOS is creating the view.
    channel.invokeMethod<void>('configure', _configuration);
  }

  @override
  void didUpdateWidget(IosGlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected ||
        oldWidget.tint != widget.tint ||
        oldWidget.brightness != widget.brightness ||
        !mapEquals(oldWidget.tabs, widget.tabs)) {
      _channel?.invokeMethod<void>('configure', _configuration);
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UiKitView(
        viewType: _viewType,
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
        creationParams: _configuration,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _created,
      );
}
