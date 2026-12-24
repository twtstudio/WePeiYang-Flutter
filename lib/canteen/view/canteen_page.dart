import 'dart:async';
import 'package:we_pei_yang_flutter/commons/preferences/common_prefs.dart';

import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';

import '../network/canteen_dish_item.dart';
import '../network/canteen_service.dart';
import '../network/canteen_tag_item.dart';
import 'canteen_catalog.dart';
import 'canteen_daily_recommender.dart';
import 'canteen_live_catalog.dart';
import 'canteen_menu_page.dart';
import 'canteen_my_wishes_page.dart';
import 'canteen_profile_page.dart';
import 'canteen_widgets.dart';
import 'canteen_theme.dart';
import 'canteen_ui_helpers.dart';
import 'canteen_wish_page.dart';
import 'canteen_session_route.dart';

typedef _TagGroup = ({
  String name,
  int sortOrder,
  List<CanteenTagItem> tags,
});

enum _DishSort {
  rating('rating', '评分优先'),
  priceAsc('price_asc', '价格从低到高'),
  priceDesc('price_desc', '价格从高到低'),
  latest('latest', '最新上新');

  const _DishSort(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

class CanteenPage extends StatelessWidget {
  const CanteenPage({super.key, this.service});

  final CanteenService? service;

  @override
  Widget build(BuildContext context) => CanteenTheme(
        child: ValueListenableBuilder<int>(
          valueListenable: CommonPreferences.accountSession,
          builder: (_, session, __) =>
              _CanteenHome(key: ValueKey(session), service: service),
        ),
      );
}

class _CanteenHome extends StatefulWidget {
  const _CanteenHome({super.key, this.service});
  final CanteenService? service;

  @override
  State<_CanteenHome> createState() => _CanteenPageState();
}

class _CanteenPageState extends State<_CanteenHome> {
  static const _allPrices = RangeValues(0, 30);

  late final _service = widget.service ?? canteenService;
  final _wishPageKey = GlobalKey<CanteenWishPageState>();
  int _refreshTick = 0;
  late Future<List<CanteenVenue>> _venues = loadCanteenVenues(_service);
  late Future<List<_TagGroup>> _tagGroups = _loadTagGroups();
  final _selectedTagIds = <int>{};
  Timer? _searchDelay;
  var _query = '';
  var _campus = '';
  var _venueId = '';
  var _sort = _DishSort.rating;
  var _prices = _allPrices;
  var _appliedPrices = _allPrices;
  var _tabIndex = 0;
  var _hasOpenedWishTab = false;
  var _filtersExpanded = true;

  @override
  void dispose() {
    _searchDelay?.cancel();
    super.dispose();
  }

  Future<List<_TagGroup>> _loadTagGroups() async {
    final tags = await _service.fetchTags();
    final groupedTags = <Object, List<CanteenTagItem>>{};
    final seenIds = <int>{};
    for (final tag in tags) {
      final id = tag.id;
      if (!tag.isEnabled ||
          id == null ||
          tag.name == null ||
          !seenIds.add(id)) {
        continue;
      }
      final group = tag.groupId ?? tag.groupName ?? '';
      (groupedTags[group] ??= []).add(tag);
    }

    final sortedGroups = [
      for (final tags in groupedTags.values)
        (
          name: tags
                  .firstWhere((tag) => tag.groupName != null,
                      orElse: () => tags.first)
                  .groupName ??
              '其他',
          sortOrder: tags.first.groupSortOrder ?? 0,
          tags: tags
            ..sort((a, b) {
              final order = (a.sortOrder ?? 0).compareTo(b.sortOrder ?? 0);
              return order == 0 ? a.id!.compareTo(b.id!) : order;
            }),
        ),
    ];
    sortedGroups.sort((a, b) {
      final order = a.sortOrder.compareTo(b.sortOrder);
      return order == 0 ? a.name.compareTo(b.name) : order;
    });
    return sortedGroups;
  }

  void _selectTab(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _tabIndex = index;
      if (index == 1) _hasOpenedWishTab = true;
    });
  }

  void _setQuery(String value) {
    _searchDelay?.cancel();
    setState(() => _query = value.trim());
  }

  Future<void> _openVenue(CanteenVenue venue, List<CanteenVenue> venues) async {
    FocusScope.of(context).unfocus();
    final tab = await Navigator.of(context).push<int>(
      CanteenPaneRoute<int>(
        builder: (_) => CanteenMenuPage(
          venues: venues,
          initialVenueId: venue.id,
          service: _service,
        ),
      ),
    );
    if (mounted && tab != null) _selectTab(tab);
  }

  Future<void> _refreshHome() async {
    final venues = loadCanteenVenues(_service);
    setState(() {
      _venues = venues;
      _tagGroups = _loadTagGroups();
      _refreshTick++;
    });
    try {
      await venues;
    } catch (_) {
      // FutureBuilder displays the retry button when loading venues fails.
    }
  }

  static int? _campusCode(String label) => switch (label) {
        '北洋园' => 1,
        '卫津路' => 2,
        _ => null,
      };

  Future<CanteenDishPage> _loadHomeDishes({
    required String query,
    required int? canteenId,
    required int? campusCode,
    required List<int> campusCanteenIds,
    required List<int> tagIds,
    required int? minPrice,
    required int? maxPrice,
    required _DishSort sort,
    required int page,
  }) async {
    final result = await _service.searchDishes(
      query: query,
      canteenId: canteenId,
      campus: campusCode,
      tagIds: tagIds,
      minPriceCents: minPrice,
      maxPriceCents: maxPrice,
      sort: sort.wireValue,
      page: page,
    );
    if (canteenId != null || campusCode == null) return result;
    final idSet = campusCanteenIds.toSet();
    final matched = [
      for (final item in result.items)
        if (item.campus == campusCode ||
            (item.canteenId != null && idSet.contains(item.canteenId)))
          item,
    ];
    if (matched.isNotEmpty || page > 1 || campusCanteenIds.isEmpty) {
      return CanteenDishPage(
        items: matched,
        total: matched.length,
        page: result.page,
        pageSize: result.pageSize,
        totalPages: result.totalPages,
      );
    }
    // 兼容当前后端 /api/v1/dishes 尚未按 campus 参数过滤的情况：回退按校区内各食堂汇总。
    final pages = await Future.wait([
      for (final id in campusCanteenIds)
        _service.searchDishes(
          query: query,
          canteenId: id,
          tagIds: tagIds,
          minPriceCents: minPrice,
          maxPriceCents: maxPrice,
          sort: sort.wireValue,
          page: 1,
          pageSize: 10,
        ),
    ]);
    final merged = <CanteenDishItem>[];
    final seen = <int>{};
    for (final p in pages) {
      for (final item in p.items) {
        if (seen.add(item.id)) merged.add(item);
      }
    }
    merged.sort((a, b) => switch (sort) {
          _DishSort.rating => (b.rating ?? 0).compareTo(a.rating ?? 0),
          _DishSort.priceAsc =>
            (a.priceCents ?? 1 << 30).compareTo(b.priceCents ?? 1 << 30),
          _DishSort.priceDesc =>
            (b.priceCents ?? -1).compareTo(a.priceCents ?? -1),
          _DishSort.latest => b.id.compareTo(a.id),
        });
    return CanteenDishPage(
      items: merged,
      total: merged.length,
      page: 1,
      pageSize: merged.isEmpty ? 20 : merged.length,
      totalPages: 1,
    );
  }

  void _openDish(CanteenDish dish) {
    FocusScope.of(context).unfocus();
    openCanteenDish(context, dish, service: _service);
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpyTheme.of(context);
    final background = theme.get(WpyColorKey.primaryBackgroundColor);
    final textColor = theme.get(WpyColorKey.basicTextColor);
    final showingWish = _tabIndex == 1;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return Scaffold(
      backgroundColor: background,
      appBar: showingWish
          ? AppBar(
              backgroundColor: theme.get(WpyColorKey.primaryActionColor),
              foregroundColor: onPrimary,
              titleSpacing: 0,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.stars_rounded, size: 22, color: onPrimary),
                  const SizedBox(width: 6),
                  const Text('菜品上新许愿'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      CanteenPaneRoute<void>(
                        builder: (_) => CanteenMyWishesPage(
                          service: _service,
                          onWishWithdrawn: () =>
                              _wishPageKey.currentState?.refreshPublicWishes(),
                        ),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(foregroundColor: onPrimary),
                  child: const Text('我的许愿'),
                ),
              ],
            )
          : null,
      body: IndexedStack(
        index: _tabIndex,
        sizing: StackFit.expand,
        children: [
          _buildHome(theme, background, textColor),
          TickerMode(
            enabled: showingWish,
            child: _hasOpenedWishTab
                ? CanteenWishPage(
                    key: _wishPageKey,
                    service: _service,
                    showMyWishesButton: false,
                  )
                : const SizedBox.shrink(),
          ),
          CanteenProfilePage(
            onTabSelected: _selectTab,
            service: _service,
            active: _tabIndex == 2,
          ),
        ],
      ),
      bottomNavigationBar: CanteenNavigationBar(
        index: _tabIndex,
        onSelected: _selectTab,
      ),
    );
  }

  Widget _buildHome(WpyTheme theme, Color background, Color textColor) {
    final accent = theme.get(WpyColorKey.primaryActionColor);
    final tint = accent.withValues(alpha: .17);
    final filterBackground = Color.alphaBlend(tint, background);
    final prices = _appliedPrices;
    final minPrice = prices.start == 0 ? null : (prices.start * 100).round();
    // 滑块右端停在最大值表示不限上限。
    final maxPrice =
        prices.end >= _allPrices.end ? null : (prices.end * 100).round();
    final query = _query;
    final tagIds = _selectedTagIds.toList()..sort();

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .48],
          colors: [tint, background],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: FutureBuilder<List<CanteenVenue>>(
              future: _venues,
              builder: (context, snapshot) {
                final venues = snapshot.data ?? const <CanteenVenue>[];
                final campuses = <String>[];
                for (final venue in venues) {
                  if (venue.campus.isNotEmpty &&
                      !campuses.contains(venue.campus)) {
                    campuses.add(venue.campus);
                  }
                }
                final activeCampus =
                    campuses.contains(_campus) ? _campus : '';
                final visibleVenues = activeCampus.isEmpty
                    ? venues
                    : [
                        for (final venue in venues)
                          if (venue.campus == activeCampus) venue,
                      ];
                final activeVenueId =
                    visibleVenues.any((venue) => venue.id == _venueId)
                        ? _venueId
                        : '';
                final activeCanteenId = int.tryParse(activeVenueId);
                final activeCampusCode = activeCanteenId == null
                    ? _campusCode(activeCampus)
                    : null;
                final campusCanteenIds = <int>[
                  for (final venue in visibleVenues)
                    if (int.tryParse(venue.id) case final id?) id,
                ];
                final activeHasFilters = activeCanteenId != null ||
                    minPrice != null ||
                    maxPrice != null ||
                    tagIds.isNotEmpty;
                return RefreshIndicator(
                  onRefresh: _refreshHome,
                  child: CanteenDishFeed(
                    request: (
                      query,
                      activeCampus,
                      activeCanteenId,
                      minPrice,
                      maxPrice,
                      tagIds.join(','),
                      _sort.wireValue,
                      _refreshTick,
                    ),
                    loadPage: (page) => _loadHomeDishes(
                      query: query,
                      canteenId: activeCanteenId,
                      campusCode: activeCampusCode,
                      campusCanteenIds: campusCanteenIds,
                      tagIds: tagIds,
                      minPrice: minPrice,
                      maxPrice: maxPrice,
                      sort: _sort,
                      page: page,
                    ),
                    toDish: (dish) => presentCanteenDish(dish),
                    onOpen: _openDish,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    header: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            if (Navigator.of(context).canPop())
                              IconButton(
                                tooltip: '返回',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                                icon: Icon(Icons.arrow_back, color: textColor),
                              ),
                            Expanded(
                              child: TextField(
                                onChanged: (value) {
                                  _searchDelay?.cancel();
                                  _searchDelay = Timer(
                                    const Duration(milliseconds: 350),
                                    () => _setQuery(value),
                                  );
                                },
                                onSubmitted: _setQuery,
                                style: TextStyle(color: textColor),
                                textInputAction: TextInputAction.search,
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: '搜索菜品，发现今天的好味道',
                                  prefixIcon: Icon(Icons.search, color: accent),
                                  filled: true,
                                  fillColor: background,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(28),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (campuses.length > 1)
                          _campusSwitcher(
                            campuses,
                            activeCampus,
                            background,
                            textColor,
                            canteenForeground(accent, background),
                          ),
                        const SizedBox(height: 14),
                        if (snapshot.connectionState != ConnectionState.done)
                          const CanteenLoadingIndicator(
                            padding: EdgeInsets.symmetric(vertical: 12),
                          )
                        else if (snapshot.hasError)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _venues = loadCanteenVenues(_service);
                              });
                            },
                            child: const Text('食堂加载失败，点击重试'),
                          )
                        else if (visibleVenues.isEmpty)
                          const Center(child: Text('暂无开放食堂'))
                        else
                          _venueCards(visibleVenues, background, textColor,
                              canteenForeground(accent, background)),
                        if (query.isEmpty &&
                            minPrice == null &&
                            maxPrice == null &&
                            tagIds.isEmpty)
                          _HomeRecommendations(
                            service: _service,
                            canteenId: activeCanteenId ??
                                (activeCampus.isNotEmpty &&
                                        campusCanteenIds.length == 1
                                    ? campusCanteenIds.first
                                    : null),
                            onOpen: _openDish,
                          ),
                        _filters(visibleVenues, activeHasFilters, background,
                            canteenForeground(accent, filterBackground)),
                        _discoverHeader(textColor, background,
                            canteenForeground(accent, filterBackground)),
                      ],
                    ),
                  ),
                );
              },
            ),
        ),
      ),
      ),
    );
  }

  Widget _campusSwitcher(
    List<String> campuses,
    String activeCampus,
    Color background,
    Color textColor,
    Color labelColor,
  ) {
    final options = ['', ...campuses];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final campus in options)
            ChoiceChip(
              key: ValueKey('canteen-campus-${campus.isEmpty ? 'all' : campus}'),
              label: Text(campus.isEmpty ? '全部校区' : campus),
              selected: activeCampus == campus,
              backgroundColor: background,
              labelStyle: TextStyle(
                color: activeCampus == campus ? labelColor : textColor,
                fontWeight:
                    activeCampus == campus ? FontWeight.w600 : FontWeight.normal,
              ),
              onSelected: (_) {
                if (_campus == campus) return;
                setState(() {
                  _campus = campus;
                  _venueId = '';
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _venueCards(
    List<CanteenVenue> venues,
    Color background,
    Color textColor,
    Color labelColor,
  ) {
    return SizedBox(
      height: 60,
      child: ListView.separated(
        primary: false,
        scrollDirection: Axis.horizontal,
        itemCount: venues.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final venue = venues[index];
          return Material(
            color: background,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('venue-' + venue.id),
              onTap: () => _openVenue(venue, venues),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 36,
                      child: DishPhoto(imageUrl: venue.imageUrl),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(venue.name,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.bold,
                            )),
                        if (venue.campus.isNotEmpty)
                          Text(venue.campus,
                              style: TextStyle(color: labelColor, fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tagFilters(Color labelColor) {
    return FutureBuilder<List<_TagGroup>>(
      future: _tagGroups,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const CanteenLoadingIndicator(
            padding: EdgeInsets.symmetric(vertical: 8),
          );
        }
        if (snapshot.hasError) {
          return Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                setState(() {
                  _tagGroups = _loadTagGroups();
                });
              },
              child: const Text('标签加载失败，点击重试'),
            ),
          );
        }

        final groups = snapshot.data;
        if (groups == null || groups.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '暂无可筛选标签',
              style: TextStyle(
                color: labelColor,
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final group in groups) ...[
              const SizedBox(height: 8),
              Text(group.name, style: TextStyle(color: labelColor)),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final tag in group.tags)
                    FilterChip(
                      key: ValueKey('canteen-tag-' + tag.id.toString()),
                      label: Text(tag.name!),
                      selected: _selectedTagIds.contains(tag.id),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _selectedTagIds.add(tag.id!);
                          } else {
                            _selectedTagIds.remove(tag.id);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _discoverHeader(Color textColor, Color background, Color labelColor) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '发现美味',
              style: TextStyle(
                color: textColor,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<_DishSort>(
              key: const ValueKey('canteen-dish-sort'),
              value: _sort,
              isDense: true,
              dropdownColor: background,
              style: TextStyle(color: labelColor, fontSize: 13),
              iconEnabledColor: labelColor,
              items: [
                for (final option in _DishSort.values)
                  DropdownMenuItem(
                    value: option,
                    child: Text(option.label),
                  ),
              ],
              onChanged: (value) {
                if (value == null || value == _sort) return;
                setState(() => _sort = value);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters(
    List<CanteenVenue> venues,
    bool hasFilters,
    Color background,
    Color labelColor,
  ) {
    final lower = _prices.start.round();
    final upper = _prices.end.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.filter_alt_outlined, size: 18, color: labelColor),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '筛选标签',
                style: TextStyle(
                  color: labelColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (hasFilters)
              TextButton(
                onPressed: () => setState(() {
                  _venueId = '';
                  _prices = _allPrices;
                  _appliedPrices = _allPrices;
                  _selectedTagIds.clear();
                }),
                child: const Text('重置'),
              ),
            TextButton.icon(
              key: const ValueKey('toggle-canteen-filters'),
              onPressed: () {
                setState(() => _filtersExpanded = !_filtersExpanded);
              },
              icon: Icon(
                _filtersExpanded ? Icons.expand_less : Icons.expand_more,
              ),
              label: Text(_filtersExpanded ? '收起' : '展开'),
            ),
          ],
        ),
        if (_filtersExpanded) ...[
          DropdownButton<String>(
            value: venues.any((venue) => venue.id == _venueId) ? _venueId : '',
            isExpanded: true,
            dropdownColor: background,
            items: [
              const DropdownMenuItem(value: '', child: Text('全部食堂')),
              for (final venue in venues)
                DropdownMenuItem(value: venue.id, child: Text(venue.name)),
            ],
            onChanged: (value) => setState(() => _venueId = value ?? ''),
          ),
          _tagFilters(labelColor),
          Text(
            _prices == _allPrices
                ? '价格不限'
                : upper >= _allPrices.end
                    ? '价格 $lower 元以上'
                    : '价格 $lower–$upper 元',
            style: TextStyle(color: labelColor),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: RangeSlider(
                max: _allPrices.end,
                divisions: _allPrices.end.toInt(),
                values: _prices,
                labels: RangeLabels(
                  '$lower 元',
                  upper >= _allPrices.end ? '不限' : '$upper 元',
                ),
                onChanged: (values) => setState(() => _prices = values),
                onChangeEnd: (values) =>
                    setState(() => _appliedPrices = values),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _HomeRecommendations extends StatefulWidget {
  const _HomeRecommendations({
    required this.service,
    required this.canteenId,
    required this.onOpen,
  });

  final CanteenService service;
  final int? canteenId;
  final ValueChanged<CanteenDish> onOpen;

  @override
  State<_HomeRecommendations> createState() => _HomeRecommendationsState();
}

class _HomeRecommendationsState extends State<_HomeRecommendations> {
  late Future<CanteenDish?> _recommendation = _load();

  @override
  void initState() {
    super.initState();
    canteenRatingsRevision.addListener(_reload);
  }

  void _reload() {
    setState(() {
      _recommendation = _load();
    });
  }

  @override
  void dispose() {
    canteenRatingsRevision.removeListener(_reload);
    super.dispose();
  }

  Future<CanteenDish?> _load() async {
    final item = await CanteenDailyRecommender(widget.service).recommend(
      canteenId: widget.canteenId,
    );
    return item == null ? null : presentCanteenDish(item);
  }

  @override
  void didUpdateWidget(_HomeRecommendations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.canteenId != widget.canteenId ||
        oldWidget.service != widget.service) {
      _recommendation = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<CanteenDish?>(
      future: _recommendation,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const CanteenLoadingIndicator(
            padding: EdgeInsets.symmetric(vertical: 12),
          );
        }
        if (snapshot.hasError) {
          return TextButton(
            onPressed: () {
              setState(() {
                _recommendation = _load();
              });
            },
            child: const Text('推荐加载失败，点击重试'),
          );
        }

        final dish = snapshot.data;
        if (dish == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: CanteenDishCard(
            dish: dish,
            featured: true,
            onTap: () => widget.onOpen(dish),
          ),
        );
      },
    );
  }
}
