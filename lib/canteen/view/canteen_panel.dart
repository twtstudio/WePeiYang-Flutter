import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_occupancy_service.dart';
import 'canteen_theme.dart';

class CanteenPanel extends StatefulWidget {
  const CanteenPanel({super.key, this.service});

  final CanteenOccupancyService? service;

  @override
  State<CanteenPanel> createState() => _CanteenPanelState();
}

class _CanteenPanelState extends State<CanteenPanel> {
  var _campus = CanteenOccupancyCampus.beiyang;
  late Future<CanteenOccupancySnapshot?> _occupancy = _fetch();

  Future<CanteenOccupancySnapshot?> _fetch() async {
    try {
      return await (widget.service ?? canteenOccupancyService).fetch();
    } on Exception {
      return null;
    }
  }

  Future<void> _refresh() {
    final request = _fetch();
    setState(() {
      _occupancy = request;
    });
    return request;
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final secondary = canteenForeground(
        theme.get(WpyColorKey.secondaryTextColor), background);

    return DefaultTabController(
      length: CanteenOccupancyCampus.values.length,
      child: FutureBuilder<CanteenOccupancySnapshot?>(
        future: _occupancy,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '食堂实时人数',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '刷新人数',
                      onPressed: loading ? null : _refresh,
                      icon: const Icon(Icons.refresh),
                      color: accent,
                    ),
                  ],
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: canteenForeground(accent, background),
                  unselectedLabelColor: secondary,
                  indicatorColor: accent,
                  tabs: [
                    for (final campus in CanteenOccupancyCampus.values)
                      Tab(text: campus.label),
                  ],
                  onTap: (index) => setState(
                      () => _campus = CanteenOccupancyCampus.values[index]),
                ),
                Expanded(child: _buildCounts(snapshot, theme)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCounts(
    AsyncSnapshot<CanteenOccupancySnapshot?> snapshot,
    WpyTheme theme,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return Center(
        child: CircularProgressIndicator(
          color: theme.get(WpyColorKey.primaryActionColor),
          semanticsLabel: '正在读取实时人数',
        ),
      );
    }
    final data = snapshot.data;
    if (data == null) {
      return _refreshableNotice(
        theme: theme,
        icon: Icons.cloud_off_outlined,
        title: '人数读取失败',
        subtitle: '请检查网络后刷新重试',
        showRetry: true,
      );
    }
    if (data.closureNotice case final notice?) {
      return _refreshableNotice(
        theme: theme,
        icon: Icons.nightlight_round,
        title: '人数统计系统已关闭',
        subtitle: '$notice\n恢复服务后可手动刷新',
        showRetry: true,
      );
    }
    final counts = data.counts.where((count) => count.areaId == _campus.areaId);
    if (counts.isEmpty) {
      return _refreshableNotice(
        theme: theme,
        icon: Icons.restaurant_outlined,
        title: '本校区暂无人数数据',
        showRetry: true,
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          if (data.serverTime case final serverTime?)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '服务端更新：$serverTime',
                    style: TextStyle(
                      color: theme.get(WpyColorKey.secondaryTextColor),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '服务时段每分钟更新，支持下拉刷新',
                    style: TextStyle(
                      color: theme.get(WpyColorKey.secondaryTextColor),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          for (final count in counts) _buildCard(count, theme),
        ],
      ),
    );
  }

  Widget _refreshableNotice({
    required WpyTheme theme,
    required IconData icon,
    required String title,
    String? subtitle,
    bool showRetry = false,
  }) {
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = canteenForeground(
        theme.get(WpyColorKey.secondaryTextColor), background);
    final accent = canteenForeground(
        theme.get(WpyColorKey.primaryActionColor), background);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 36, color: secondary),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: secondary,
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                    ],
                    if (showRetry) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _refresh,
                        style: TextButton.styleFrom(foregroundColor: accent),
                        child: const Text('重新获取'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(CanteenOccupancyCount count, WpyTheme theme) {
    final ratio = count.occupancyRatio;
    final crowded = ratio != null && ratio > 1.1;
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final background = theme.get(WpyColorKey.secondaryBackgroundColor);
    final secondary = canteenForeground(
        theme.get(WpyColorKey.secondaryTextColor), background);
    final track = Color.alphaBlend(accent.withValues(alpha: .14), background);
    final fill = canteenForeground(
        crowded ? theme.get(WpyColorKey.warningColor) : accent, track,
        minContrast: 3);
    final people = count.people;
    final seats = count.seats;
    final statusBadge = count.paused
        ? '停伙'
        : crowded
            ? '拥挤'
            : people != null
                ? '正常供餐'
                : null;
    final badgeColor = crowded || count.paused
        ? canteenForeground(theme.get(WpyColorKey.warningColor), background)
        : canteenForeground(accent, background);

    return Card(
      elevation: 0,
      color: background,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    count.name,
                    style: TextStyle(
                      color: theme.get(WpyColorKey.basicTextColor),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (statusBadge != null)
                  Text(
                    statusBadge,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (count.paused)
              Text('暂停供餐', style: TextStyle(color: secondary, fontSize: 13))
            else
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    people == null ? '暂无在座人数' : '$people 人在座',
                    style: TextStyle(
                      color: canteenForeground(accent, background),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (seats != null)
                    Text(
                      '共 $seats 个座位',
                      style: TextStyle(color: secondary, fontSize: 12),
                    ),
                ],
              ),
            if (ratio != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0).toDouble(),
                  minHeight: 6,
                  color: fill,
                  backgroundColor: track,
                  stopIndicatorColor: fill,
                  semanticsLabel: '座位占用比例',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '落座比例 ${(ratio * 100).round()}%',
                style: TextStyle(color: secondary, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
