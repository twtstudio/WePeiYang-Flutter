import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/util/toast_provider.dart';
import 'package:we_pei_yang_flutter/commons/widgets/loading.dart';
import 'package:we_pei_yang_flutter/feedback/view/image_view/image_view_page.dart';
import 'package:wechat_assets_picker/wechat_assets_picker.dart';

/// Displays a WePeiYang-styled toast using [ToastProvider], falling back to
/// [ScaffoldMessenger] in isolated widget tests where [ToastProvider.init]
/// has not been run.
void showCanteenToast(
  BuildContext context,
  String message, {
  bool isError = false,
  bool isSuccess = false,
}) {
  if (message.isEmpty) return;
  try {
    if (isError) {
      ToastProvider.error(message);
    } else if (isSuccess) {
      ToastProvider.success(message);
    } else {
      ToastProvider.running(message);
    }
    return;
  } on Error {
    // Fallback in widget tests where ToastProvider / ScreenUtil is uninitialized.
  }
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(message)),
  );
}

/// Centered WePeiYang [Loading] animation with optional accessibility label.
class CanteenLoadingIndicator extends StatelessWidget {
  const CanteenLoadingIndicator({
    super.key,
    this.semanticsLabel,
    this.padding = const EdgeInsets.symmetric(vertical: 16),
  });

  final String? semanticsLabel;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final indicator = Padding(
      padding: padding,
      child: const Center(child: Loading()),
    );
    if (semanticsLabel == null) return indicator;
    return Semantics(
      label: semanticsLabel,
      child: indicator,
    );
  }
}

/// Triggers [onLoadMore] automatically as the user scrolls near the bottom.
class CanteenInfiniteScroll extends StatelessWidget {
  const CanteenInfiniteScroll({
    super.key,
    required this.hasMore,
    required this.loading,
    this.hasError = false,
    required this.onLoadMore,
    required this.child,
  });

  final bool hasMore;
  final bool loading;
  final bool hasError;
  final VoidCallback onLoadMore;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (hasMore &&
            !loading &&
            !hasError &&
            notification.metrics.axis == Axis.vertical &&
            notification.metrics.maxScrollExtent > 0 &&
            notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - 200) {
          onLoadMore();
        }
        return false;
      },
      child: child,
    );
  }
}

/// Opens WePeiYang's full-screen [ImageViewPage] gallery for network images.
void openCanteenImageViewer(
  BuildContext context,
  List<String> urls, {
  int initialIndex = 0,
}) {
  final valid = [
    for (final raw in urls)
      if (raw.trim().startsWith('http://') || raw.trim().startsWith('https://'))
        raw.trim(),
  ];
  if (valid.isEmpty) return;
  final index = initialIndex.clamp(0, valid.length - 1);
  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => ImageViewPage(
        ImageViewPageArgs(valid, valid.length, index, false),
      ),
    ),
  );
}

/// Picks up to [maxAssets] images using WePeiYang's [AssetPicker] and
/// compresses oversized (> 2 MB) photos before returning them as [XFile]s.
Future<List<XFile>> pickCanteenImages(
  BuildContext context, {
  required int maxAssets,
}) async {
  if (maxAssets < 1) return const [];
  final assets = await AssetPicker.pickAssets(
    context,
    pickerConfig: AssetPickerConfig(
      maxAssets: maxAssets,
      requestType: RequestType.image,
      themeColor: WpyTheme.of(context).get(WpyColorKey.primaryActionColor),
    ),
  );
  if (assets == null || assets.isEmpty) return const [];
  final results = <XFile>[];
  for (final asset in assets.take(maxAssets)) {
    File? file = await asset.file;
    if (file == null) continue;
    for (var attempt = 0;
        file != null && file.lengthSync() > 2000 * 1024 && attempt < 5;
        attempt++) {
      final compressed = await FlutterImageCompress.compressAndGetFile(
        file.path,
        '${file.path}_canteen_$attempt.jpg',
        quality: 80,
      );
      if (compressed == null) break;
      file = File(compressed.path);
    }
    if (file != null) results.add(XFile(file.path));
  }
  return results;
}
