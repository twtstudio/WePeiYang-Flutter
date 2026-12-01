import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'canteen_catalog.dart';

const _favoritePrefix = 'canteen.favorite.';
const _historyPrefix = 'canteen.history.';

String canteenFavoriteKey(String dishId) => '$_favoritePrefix$dishId';
String _historyKey(String dishId) => '$_historyPrefix$dishId';
String _cachedDishKey(String dishId) => 'canteen.cached-dish.$dishId';

Future<void> recordCanteenDishVisit(CanteenDish dish) async {
  final preferences = SharedPreferencesAsync();
  final visitedAt = DateTime.now().millisecondsSinceEpoch;
  try {
    if (!dish.isDemo) {
      await preferences.setString(
        _cachedDishKey(dish.id),
        jsonEncode({
          'name': dish.name,
          'canteenId': dish.venue.id,
          'canteen': dish.venue.name,
          'campus': dish.venue.campus,
          'counter': dish.counter,
          'price': dish.price,
          'listedPrice': dish.listedPrice,
          'description': dish.description,
          'imageUrl': dish.imageUrl,
          'tags': dish.tags,
          'rating': dish.rating,
          'ratingCount': dish.ratingCount,
        }),
      );
    }
    await preferences.setInt(_historyKey(dish.id), visitedAt);
  } on Exception {
    // A storage failure must not prevent the detail page from opening.
  }
}

CanteenDish? _decodeCachedDish(String id, Object? stored) {
  if (stored is! String) return null;
  try {
    final data = jsonDecode(stored) as Map<String, Object?>;
    return CanteenDish(
      id: id,
      name: data['name'] as String,
      venue: CanteenVenue(
        id: data['canteenId'] as String,
        name: data['canteen'] as String,
        campus: data['campus'] as String,
      ),
      counter: data['counter'] as String,
      price: data['price'] as num?,
      listedPrice: data['listedPrice'] as String?,
      description: data['description'] as String?,
      imageUrl: data['imageUrl'] as String?,
      tags: List<String>.from(data['tags'] as List),
      rating: (data['rating'] as num?)?.toDouble(),
      ratingCount: data['ratingCount'] as int?,
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

Future<({List<CanteenDish> dishes, Map<String, Object?> entries})> _loadRecords(
    String prefix) async {
  final preferences = SharedPreferencesAsync();
  final keys = (await preferences.getKeys())
      .where((key) => key.startsWith(prefix))
      .toSet();
  final ids = keys.map((key) => key.substring(prefix.length)).toSet();
  if (ids.isEmpty)
    return (dishes: <CanteenDish>[], entries: <String, Object?>{});

  final entries = await preferences.getAll(
    allowList: {...keys, for (final id in ids) _cachedDishKey(id)},
  );
  final dishes = [
    for (final dish in canteenDishes)
      if (ids.contains(dish.id)) dish,
    for (final id in ids)
      if (_decodeCachedDish(id, entries[_cachedDishKey(id)]) case final dish?)
        dish,
  ];
  return (dishes: dishes, entries: entries);
}

Future<List<CanteenDish>> loadCanteenFavorites() async {
  final records = await _loadRecords(_favoritePrefix);
  return records.dishes
      .where((dish) => records.entries[canteenFavoriteKey(dish.id)] == true)
      .toList();
}

Future<List<CanteenDish>> loadCanteenHistory() async {
  final records = await _loadRecords(_historyPrefix);
  final visits = <({CanteenDish dish, int visitedAt})>[
    for (final dish in records.dishes)
      if (records.entries[_historyKey(dish.id)] case int visitedAt)
        (dish: dish, visitedAt: visitedAt),
  ];
  visits.sort((a, b) {
    final byTime = b.visitedAt.compareTo(a.visitedAt);
    return byTime != 0 ? byTime : a.dish.id.compareTo(b.dish.id);
  });
  return visits.map((visit) => visit.dish).toList();
}
