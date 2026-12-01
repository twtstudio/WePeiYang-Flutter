import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';
import 'package:we_pei_yang_flutter/commons/widgets/wpy_pic.dart';

import 'canteen_widgets.dart';

class CanteenFeedbackQr {
  const CanteenFeedbackQr({required this.label, required this.imageUrl});

  final String label;
  final String imageUrl;
}

// 用后台提供的正式二维码地址配置以下两组入口。
const canteenDishFeedbackQrs = <CanteenFeedbackQr>[];
const canteenMiniProgramFeedbackQrs = <CanteenFeedbackQr>[];

class CanteenFeedbackPage extends StatelessWidget {
  const CanteenFeedbackPage({
    super.key,
    this.dishQrs = canteenDishFeedbackQrs,
    this.miniProgramQrs = canteenMiniProgramFeedbackQrs,
  });

  final List<CanteenFeedbackQr> dishQrs;
  final List<CanteenFeedbackQr> miniProgramQrs;

  Future<void> _openQr(
    BuildContext context,
    String title,
    List<CanteenFeedbackQr> entries,
  ) async {
    final tab = await Navigator.of(context).push<int>(
      PaneRoute<int>(
        builder: (_) => _FeedbackQrPage(title: title, entries: entries),
      ),
    );

    if (tab != null && context.mounted) Navigator.of(context).pop(tab);
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final accent = theme.get(WpyColorKey.linkBlue);

    return CanteenPersonalScaffold(
      title: '意见反馈',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '您需要反馈的是？',
            style: TextStyle(
              color: textColor,
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 18),
          Card(
            color: theme.get(WpyColorKey.primaryBackgroundColor),
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: Icon(Icons.restaurant_menu, color: accent),
              title: const Text('菜品反馈'),
              textColor: textColor,
              trailing: Icon(Icons.chevron_right, color: accent),
              onTap: () => _openQr(context, '菜品反馈', dishQrs),
            ),
          ),
          Card(
            color: theme.get(WpyColorKey.primaryBackgroundColor),
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.chat_bubble_outline, color: accent),
              title: const Text('小程序反馈'),
              textColor: textColor,
              trailing: Icon(Icons.chevron_right, color: accent),
              onTap: () => _openQr(context, '小程序反馈', miniProgramQrs),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackQrPage extends StatelessWidget {
  const _FeedbackQrPage({required this.title, required this.entries});

  final String title;
  final List<CanteenFeedbackQr> entries;

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);

    return CanteenPersonalScaffold(
      title: title,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (entries.isEmpty)
            Text('${title}二维码待配置', style: TextStyle(color: secondary)),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                color: theme.get(WpyColorKey.primaryBackgroundColor),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _FeedbackQrImage(entry: entry),
                      const SizedBox(height: 10),
                      Text(entry.label, style: TextStyle(color: textColor)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FeedbackQrImage extends StatelessWidget {
  const _FeedbackQrImage({required this.entry});

  final CanteenFeedbackQr entry;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(entry.imageUrl.trim());
    final valid = uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;

    if (!valid) {
      return Text(
        '二维码地址待配置',
        style: TextStyle(
          color: WpyTheme.of(context).get(WpyColorKey.secondaryTextColor),
        ),
      );
    }

    return LayoutBuilder(
      builder: (_, constraints) {
        final size = constraints.maxWidth.clamp(0.0, 200.0).toDouble();
        return Semantics(
          image: true,
          label: '${entry.label}二维码',
          child: ColoredBox(
            color: Colors.white,
            child: WpyPic(
              uri.toString(),
              width: size,
              height: size,
              fit: BoxFit.contain,
            ),
          ),
        );
      },
    );
  }
}
