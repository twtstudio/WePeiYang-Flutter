import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

import 'canteen_theme.dart';

/// A pushed page or editor belongs to the account that opened it.
WidgetBuilder canteenSessionRoute(WidgetBuilder builder) {
  final openedIn = CommonPreferences.accountSession.value;
  return (context) => ValueListenableBuilder<int>(
        valueListenable: CommonPreferences.accountSession,
        builder: (context, session, _) {
          if (session == openedIn) {
            return CanteenTheme(child: Builder(builder: builder));
          }
          final route = ModalRoute.of(context);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (route != null && route.isActive) {
              route.navigator?.removeRoute(route);
            }
          });
          return const SizedBox.shrink();
        },
      );
}

class CanteenPaneRoute<T> extends PaneRoute<T> {
  CanteenPaneRoute({required WidgetBuilder builder})
      : super(builder: canteenSessionRoute(builder));
}

Future<T?> showCanteenDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) =>
    showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: canteenSessionRoute(builder),
    );

Future<T?> showCanteenBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool isDismissible = true,
  bool enableDrag = true,
}) =>
    showModalBottomSheet<T>(
      context: context,
      builder: canteenSessionRoute(builder),
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
    );
