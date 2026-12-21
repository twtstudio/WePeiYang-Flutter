import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_service.dart';
import '../network/canteen_window_item.dart';
import 'canteen_catalog.dart';
import 'canteen_live_catalog.dart';
import 'canteen_ui_helpers.dart';
import 'canteen_widgets.dart';

class CanteenMenuPage extends StatefulWidget {
  const CanteenMenuPage({
    super.key,
    required this.venues,
    required this.initialVenueId,
    required this.service,
  });

  final List<CanteenVenue> venues;
  final String initialVenueId;
  final CanteenService service;

  @override
  State<CanteenMenuPage> createState() => _CanteenMenuPageState();
}

class _CanteenMenuPageState extends State<CanteenMenuPage> {
  late int _venueIndex = widget.venues.indexWhere(
    (venue) => venue.id == widget.initialVenueId,
  );
  CanteenVenue get _venue => widget.venues[_venueIndex];
  late Future<CanteenListItem> _venueDetail = _loadVenueDetail();
  late Future<List<CanteenWindowItem>> _windows = _loadWindows();
  CanteenWindowItem? _window;
  Timer? _searchDelay;
  var _query = '';

  @override
  void dispose() {
    _searchDelay?.cancel();
    super.dispose();
  }

  Future<CanteenListItem> _loadVenueDetail() {
    final future = widget.service.fetchCanteenDetail(int.parse(_venue.id));
    // 接住重建前的异常，FutureBuilder 会处理请求的原始结果。
    future.ignore();
    return future;
  }

  Future<List<CanteenWindowItem>> _loadWindows() {
    final request = widget.service.fetchWindows(int.parse(_venue.id)).then(
          (windows) =>
              windows.where((window) => window.isEnabled != false).toList(),
        );
    request.ignore();
    return request;
  }

  Future<CanteenDishPage> _loadPage({
    required int canteenId,
    required int? windowId,
    required String keyword,
    required int page,
  }) async {
    if (keyword.isNotEmpty) {
      return widget.service.searchDishes(
        canteenId: canteenId,
        windowId: windowId,
        query: keyword,
        page: page,
      );
    }
    if (windowId == null) {
      return widget.service.fetchCanteenDishes(canteenId, page: page);
    }
    final dishes = await widget.service.fetchWindowDishes(windowId);
    return CanteenDishPage(
      items: dishes,
      page: 1,
      pageSize: dishes.length,
      total: dishes.length,
      totalPages: 1,
    );
  }

  void _setQuery(String value) {
    _searchDelay?.cancel();
    setState(() => _query = value.trim());
  }

  void _changeVenue(int amount) {
    FocusScope.of(context).unfocus();
    setState(() {
      _venueIndex += amount;
      _window = null;
      _venueDetail = _loadVenueDetail();
      _windows = _loadWindows();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final cardColor = theme.get(WpyColorKey.secondaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final venue = _venue;
    final canteenId = int.parse(venue.id);
    final window = _window;
    final query = _query;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: FutureBuilder<CanteenListItem>(
          future: _venueDetail,
          builder: (context, snapshot) {
            final name = snapshot.connectionState == ConnectionState.done
                ? snapshot.data?.name?.trim()
                : null;
            return Text(
              name == null || name.isEmpty ? venue.name : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            );
          },
        ),
        backgroundColor: background,
        foregroundColor: textColor,
        flexibleSpace: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [accent.withValues(alpha: .20), background],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: '上一家食堂',
            onPressed: _venueIndex > 0 ? () => _changeVenue(-1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: '下一家食堂',
            onPressed: _venueIndex < widget.venues.length - 1
                ? () => _changeVenue(1)
                : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (constraints.maxHeight >= 112)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: TextField(
                      onChanged: (value) {
                        _searchDelay?.cancel();
                        _searchDelay = Timer(
                          const Duration(milliseconds: 350),
                          () => _setQuery(value),
                        );
                      },
                      onSubmitted: _setQuery,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: window == null ? '搜索本食堂菜品' : '搜索本窗口菜品',
                        prefixIcon: Icon(Icons.search, color: accent),
                        filled: true,
                        fillColor: cardColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: math.min(140.0, constraints.maxWidth * .30),
                        child: Material(
                          color: cardColor,
                          child: _windowList(textColor, accent),
                        ),
                      ),
                      Expanded(
                        child: CanteenDishFeed(
                          request: (canteenId, window?.id, query),
                          loadPage: (page) => _loadPage(
                            canteenId: canteenId,
                            windowId: window?.id,
                            keyword: query,
                            page: page,
                          ),
                          toDish: (item) => presentCanteenDish(item,
                              venue: venue, window: window),
                          onOpen: (dish) {
                            FocusScope.of(context).unfocus();
                            openCanteenDish(context, dish,
                                service: widget.service);
                          },
                          padding: const EdgeInsets.all(10),
                          header: _venueDescription(cardColor, textColor),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: CanteenNavigationBar(
        index: 0,
        onSelected: (index) => Navigator.of(context).pop(index),
      ),
    );
  }

  Widget _venueDescription(Color cardColor, Color textColor) {
    return FutureBuilder<CanteenListItem>(
      future: _venueDetail,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        if (snapshot.hasError) {
          return TextButton(
            onPressed: () {
              final request = _loadVenueDetail();
              setState(() {
                _venueDetail = request;
              });
            },
            child: const Text('食堂介绍加载失败，重试'),
          );
        }

        final description = snapshot.data?.description?.trim();
        if (description == null || description.isEmpty) {
          return const SizedBox.shrink();
        }
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          color: cardColor,
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(description, style: TextStyle(color: textColor)),
          ),
        );
      },
    );
  }

  Widget _windowList(Color textColor, Color accent) {
    return FutureBuilder<List<CanteenWindowItem>>(
      future: _windows,
      builder: (context, snapshot) {
        final windows = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        return ListView(
          key: ValueKey(_venue.id),
          primary: false,
          children: [
            _windowButton(null, textColor, accent),
            if (snapshot.connectionState != ConnectionState.done)
              const CanteenLoadingIndicator(
                padding: EdgeInsets.symmetric(vertical: 12),
              )
            else if (snapshot.hasError)
              TextButton(
                onPressed: () => setState(() {
                  _windows = _loadWindows();
                }),
                child: const Text('窗口加载失败，重试'),
              )
            else if (windows == null || windows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text('暂无开放窗口'),
              )
            else
              for (final item in windows)
                _windowButton(item, textColor, accent),
          ],
        );
      },
    );
  }

  Widget _windowButton(
    CanteenWindowItem? window,
    Color textColor,
    Color accent,
  ) {
    final selected = _window?.id == window?.id;
    final key = window?.id.toString() ?? 'all';
    return ListTile(
      key: ValueKey('counter-$key'),
      dense: true,
      selected: selected,
      selectedTileColor: accent.withValues(alpha: .13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      title: Text(
        window?.name ?? '全部窗口',
        style: TextStyle(
          color: selected ? accent : textColor,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          fontSize: 12,
        ),
      ),
      onTap: () {
        FocusScope.of(context).unfocus();
        setState(() => _window = window);
      },
    );
  }
}
