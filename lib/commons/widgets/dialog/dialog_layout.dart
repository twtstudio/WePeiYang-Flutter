import 'dart:math' as math;

import '../ios_window_viewport.dart';

import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

class WbyDialogLayout extends StatelessWidget {
  final Widget child;
  final bool bottomPadding;

  const WbyDialogLayout({
    Key? key,
    required this.child,
    this.bottomPadding = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final size = DialogSize.getSize(context);

    return Container(
      width: size.dialogWidth,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size.dialogRadius),
        color: WpyTheme.of(context).get(WpyColorKey.primaryBackgroundColor),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: size.verticalPadding,
          bottom: bottomPadding ? size.verticalPadding : 0,
        ),
        child: child,
      ),
    );
  }
}

class DialogSize {
  final double dialogWidth;
  final double horizontalPadding;
  final double verticalPadding;
  final double dialogRadius;

  DialogSize._(this.dialogWidth, this.horizontalPadding, this.verticalPadding,
      this.dialogRadius);

  factory DialogSize.getSize(BuildContext context) {
    final windowWidth = MediaQuery.of(context).size.width;
    final width = windowWidth * 0.77;
    final dialogWidth =
        IosWindowControls.isDuoOf(context) ? math.min(width, 400.0) : width;
    final horizontalPadding = dialogWidth * 0.1;
    final verticalPadding = dialogWidth * 0.07;
    final dialogRadius = dialogWidth * 0.077;
    return DialogSize._(
      dialogWidth,
      horizontalPadding,
      verticalPadding,
      dialogRadius,
    );
  }
}
