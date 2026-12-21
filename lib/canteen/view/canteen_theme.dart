import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

/// Keeps the theme hue when possible, adjusting towards black or white only
/// as far as needed for the opaque background.
Color canteenForeground(Color preferred, Color background,
    {double minContrast = 4.5}) {
  final surface = background.computeLuminance();
  bool readable(Color color) {
    final value = color.computeLuminance();
    return value >= surface
        ? value + .05 >= minContrast * (surface + .05)
        : surface + .05 >= minContrast * (value + .05);
  }

  if (readable(preferred)) return preferred;
  final target = surface > .179 ? Colors.black : Colors.white;
  for (var step = 1; step < 8; step++) {
    final adjusted = Color.lerp(preferred, target, step / 8)!;
    if (readable(adjusted)) return adjusted;
  }
  return target;
}

class CanteenTheme extends StatelessWidget {
  const CanteenTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wpy = WpyTheme.of(context);
    final action = wpy.get(WpyColorKey.primaryActionColor);
    final surface = wpy.get(WpyColorKey.primaryBackgroundColor);
    final container = wpy.get(WpyColorKey.lightPrimaryContainer);
    final text = wpy.get(WpyColorKey.basicTextColor);
    final cursor = wpy.get(WpyColorKey.cursorColor);
    final base = Theme.of(context);
    final scheme = ColorScheme.fromSeed(
      seedColor: action,
      brightness: wpy.brightness,
      primary: action,
      // Pick the higher contrast foreground for the actual accent, including yellow.
      onPrimary: action.computeLuminance() > 0.179 ? Colors.black : Colors.white,
      surface: surface,
      onSurface: text,
      secondaryContainer: container,
      onSecondaryContainer: canteenForeground(text, container),
    );
    return Theme(
      data: base.copyWith(
        primaryColor: action,
        colorScheme: scheme,
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: cursor,
          selectionHandleColor: cursor,
          selectionColor: action.withValues(alpha: .24),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: canteenForeground(
                wpy.get(WpyColorKey.primaryTextButtonColor), surface),
          ),
        ),
      ),
      child: child,
    );
  }
}
