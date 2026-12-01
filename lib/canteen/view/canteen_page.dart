import 'dart:async';

import 'package:flutter/material.dart';
import 'package:we_pei_yang_flutter/commons/themes/template/wpy_theme_data.dart';
import 'package:we_pei_yang_flutter/commons/themes/wpy_theme.dart';
import 'package:we_pei_yang_flutter/commons/widgets/pane_route.dart';

import '../network/canteen_service.dart';
import '../network/canteen_tag_item.dart';
import 'canteen_catalog.dart';
import 'canteen_live_catalog.dart';
import 'canteen_menu_page.dart';
import 'canteen_profile_page.dart';
import 'canteen_widgets.dart';
import 'canteen_wish_page.dart';

typedef _TagGroup = ({
  String name,
  int sortOrder,
  List<CanteenTagItem> tags,
});

class CanteenPage extends StatefulWidget {
  const CanteenPage({super.key, this.service});

  final CanteenService? service;

  @override
  State<CanteenPage> createState() => _CanteenPageState();
}

class _CanteenPageState extends State<CanteenPage> {
  static const _titles = ['食堂', '菜品上新许愿', '我的'];
  static const _allPrices = RangeValues(0, 30);

  late final _service = widget.service ?? canteenService;
  late Future<List<CanteenVenue>> _venues = loadCanteenVenues(_service);
  late Future<List<_TagGroup>> _tagGroups = _loadTagGroups();
  final _selectedTagIds = <int>{};
  Timer? _searchDelay;
  var _query = '';
  var _venueId = '';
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
      PaneRoute<int>(
        builder: (_) => CanteenMenuPage(
          venues: venues,
          initialVenueId: venue.id,
          service: _service,
        ),
      ),
    );
    if (mounted && tab != null) _selectTab(tab);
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

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor:
            showingWish ? CanteenWishPage.headerColor(theme) : background,
        foregroundColor: showingWish ? Colors.white : textColor,
        centerTitle: true,
        title: Text(_titles[_tabIndex]),
      ),
      body: IndexedStack(
        index: _tabIndex,
        sizing: StackFit.expand,
        children: [
          _buildHome(theme, background, textColor),
          TickerMode(
            enabled: showingWish,
            child: _hasOpenedWishTab
                ? CanteenWishPage(service: _service)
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
    final accent = theme.get(WpyColorKey.linkBlue);
    final canteenId = int.tryParse(_venueId);
    final prices = _appliedPrices;
    final minPrice = prices.start == 0 ? null : (prices.start * 100).round();
    final maxPrice = prices == _allPrices ? null : (prices.end * 100).round();
    final query = _query;
    final tagIds = _selectedTagIds.toList()..sort();
    final hasFilters = canteenId != null ||
        minPrice != null ||
        maxPrice != null ||
        tagIds.isNotEmpty;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .48],
          colors: [accent.withValues(alpha: .17), background],
        ),
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: FutureBuilder<List<CanteenVenue>>(
            future: _venues,
            builder: (context, snapshot) {
              final venues = snapshot.data ?? const <CanteenVenue>[];
              return CanteenDishFeed(
                request: (
                  query,
                  canteenId,
                  minPrice,
                  maxPrice,
                  tagIds.join(',')
                ),
                loadPage: (page) => _service.searchDishes(
                  query: query,
                  canteenId: canteenId,
                  tagIds: tagIds,
                  minPriceCents: minPrice,
                  maxPriceCents: maxPrice,
                  page: page,
                ),
                toDish: (dish) => presentCanteenDish(dish),
                onOpen: _openDish,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                header: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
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
                        hintText: '搜索菜品',
                        prefixIcon: Icon(Icons.search, color: accent),
                        filled: true,
                        fillColor: background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (snapshot.connectionState != ConnectionState.done)
                      const LinearProgressIndicator()
                    else if (snapshot.hasError)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _venues = loadCanteenVenues(_service);
                          });
                        },
                        child: const Text('食堂加载失败，点击重试'),
                      )
                    else if (venues.isEmpty)
                      const Center(child: Text('暂无开放食堂'))
                    else
                      _venueCards(venues, background, textColor, accent),
                    if (query.isEmpty &&
                        minPrice == null &&
                        maxPrice == null &&
                        tagIds.isEmpty)
                      _HomeRecommendations(
                        service: _service,
                        canteenId: canteenId,
                        onOpen: _openDish,
                      ),
                    _filters(venues, hasFilters, background, accent),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _venueCards(
    List<CanteenVenue> venues,
    Color background,
    Color textColor,
    Color accent,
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
                              style: TextStyle(color: accent, fontSize: 11)),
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

  Widget _tagFilters(Color accent) {
    return FutureBuilder<List<_TagGroup>>(
      future: _tagGroups,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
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
                color: WpyTheme.of(context).get(WpyColorKey.secondaryTextColor),
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final group in groups) ...[
              const SizedBox(height: 8),
              Text(group.name, style: TextStyle(color: accent)),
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

  Widget _filters(
    List<CanteenVenue> venues,
    bool hasFilters,
    Color background,
    Color accent,
  ) {
    final lower = _prices.start.round();
    final upper = _prices.end.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child:
                  Text('筛选菜品', style: TextStyle(fontWeight: FontWeight.bold)),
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
          _tagFilters(accent),
          Text(
            _prices == _allPrices ? '价格不限' : '价格 $lower–$upper 元',
            style: TextStyle(color: accent),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: RangeSlider(
                max: _allPrices.end,
                divisions: _allPrices.end.toInt(),
                values: _prices,
                labels: RangeLabels('$lower 元', '$upper 元'),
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

  Future<CanteenDish?> _load() async {
    final items = await widget.service.fetchRecommendations(
      canteenId: widget.canteenId,
      limit: 3,
    );
    for (final item in items) {
      if (item.isAvailable != false) return presentCanteenDish(item);
    }
    return null;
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
          return const LinearProgressIndicator();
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 12, bottom: 8),
              child:
                  Text('每日推荐', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            CanteenDishCard(
              dish: dish,
              featured: true,
              onTap: () => widget.onOpen(dish),
            ),
          ],
        );
      },
    );
  }
}
