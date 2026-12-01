import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_occupancy_service.dart';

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

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final blue = theme.get(WpyColorKey.linkBlue);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final secondary = theme.get(WpyColorKey.secondaryTextColor);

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
                      onPressed: loading
                          ? null
                          : () {
                              setState(() {
                                _occupancy = _fetch();
                              });
                            },
                      icon: const Icon(Icons.refresh),
                      color: blue,
                    ),
                  ],
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: blue,
                  unselectedLabelColor: secondary,
                  indicatorColor: blue,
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
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: '正在读取实时人数'),
      );
    }
    final data = snapshot.data;
    if (data == null) return _notice('人数读取失败，请刷新重试', theme);
    if (data.closureNotice case final notice?) return _notice(notice, theme);
    final counts = data.counts.where((count) => count.areaId == _campus.areaId);
    if (counts.isEmpty) return _notice('本校区暂无人数数据', theme);

    return ListView(
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (data.serverTime case final serverTime?)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text(
              '服务端时间 $serverTime',
              style: TextStyle(
                color: theme.get(WpyColorKey.secondaryTextColor),
                fontSize: 12,
              ),
            ),
          ),
        for (final count in counts) _buildCard(count, theme),
      ],
    );
  }

  Widget _notice(String text, WpyTheme theme) => Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.get(WpyColorKey.secondaryTextColor)),
        ),
      );

  Widget _buildCard(CanteenOccupancyCount count, WpyTheme theme) {
    final ratio = count.occupancyRatio;
    final crowded = ratio != null && ratio > 1.1;
    final blue = theme.get(WpyColorKey.linkBlue);
    final people = count.people;
    final seats = count.seats;
    final status = count.paused
        ? '停伙'
        : [
            if (people == null) '暂无在座人数' else '$people 人在座',
            if (seats != null) '$seats 个座位',
            if (crowded) '拥挤',
          ].join(' · ');

    return Card(
      elevation: 0,
      color: theme.get(WpyColorKey.secondaryBackgroundColor),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              count.name,
              style: TextStyle(color: theme.get(WpyColorKey.basicTextColor)),
            ),
            const SizedBox(height: 6),
            Text(
              status,
              style: TextStyle(color: blue),
            ),
            if (ratio != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0).toDouble(),
                color: crowded ? theme.get(WpyColorKey.warningColor) : blue,
                semanticsLabel: '座位占用比例',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
