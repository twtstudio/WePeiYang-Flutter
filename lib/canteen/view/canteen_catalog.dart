import 'dart:convert';

typedef CanteenDishReview = ({String author, int stars, String content});

class CanteenVenue {
  const CanteenVenue({
    required this.id,
    required this.name,
    required this.campus,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String campus;
  final String? imageUrl;
}

class CanteenDish {
  const CanteenDish({
    required this.id,
    required this.name,
    required this.venue,
    required this.counter,
    required this.price,
    required this.tags,
    this.waitMinutes,
    this.imageUrl,
    this.reviews = const [],
    this.listedPrice,
    this.description,
    this.rating,
    this.ratingCount,
  });

  final String id;
  final String name;
  final CanteenVenue venue;
  final String counter;
  final num? price;
  final List<String> tags;
  final int? waitMinutes;
  final String? imageUrl;
  final List<CanteenDishReview> reviews;

  final String? listedPrice;
  final String? description;
  final double? rating;
  final int? ratingCount;

  int? get remoteId => int.tryParse(id);
  bool get isDemo => remoteId == null;
  String get priceText => canteenDisplayPrice(price, listedPrice);

  bool matches(String query) {
    return name.toLowerCase().contains(query) ||
        (description?.toLowerCase().contains(query) ?? false) ||
        venue.name.toLowerCase().contains(query) ||
        counter.toLowerCase().contains(query);
  }
}

String canteenDisplayPrice(num? price, String? listedPrice) {
  final text = listedPrice?.trim();
  if (text != null && text.isNotEmpty) return text;
  if (price == null) return '价格待更新';
  final formatted =
      price % 1 == 0 ? price.toStringAsFixed(0) : price.toStringAsFixed(2);
  return '¥$formatted';
}

const _venueA = CanteenVenue(id: 'demo-a', name: '食堂 A', campus: '北洋园');
const _venueB = CanteenVenue(id: 'demo-b', name: '食堂 B', campus: '北洋园');
const _venueC = CanteenVenue(id: 'demo-c', name: '食堂 C', campus: '卫津路');
const _venueD = CanteenVenue(id: 'demo-d', name: '食堂 D', campus: '卫津路');

const canteenVenues = [_venueA, _venueB, _venueC, _venueD];
const canteenTagGroups = <String, List<String>>{
  '口味': ['酸甜', '咸香', '微辣'],
  '类型': ['米饭', '面食', '素食'],
  '其他': ['现炒', '热汤'],
};

const canteenDishes = [
  CanteenDish(
    id: 'sample-tomato-egg',
    name: '番茄炒蛋',
    venue: _venueA,
    counter: '1 号窗口',
    price: 8,
    tags: ['酸甜', '现炒'],
    waitMinutes: 5,
  ),
  CanteenDish(
    id: 'sample-potato',
    name: '青椒土豆丝',
    venue: _venueA,
    counter: '2 号窗口',
    price: 7,
    tags: ['微辣', '素食', '现炒'],
    waitMinutes: 6,
  ),
  CanteenDish(
    id: 'sample-chicken-rice',
    name: '鸡腿饭',
    venue: _venueB,
    counter: '1 号窗口',
    price: 15,
    tags: ['咸香', '米饭'],
  ),
  CanteenDish(
    id: 'sample-beef-noodles',
    name: '牛肉面',
    venue: _venueC,
    counter: '3 号窗口',
    price: 14,
    tags: ['咸香', '面食', '热汤'],
    waitMinutes: 8,
  ),
  CanteenDish(
    id: 'sample-beef-rice',
    name: '牛肉饭',
    venue: _venueC,
    counter: '4 号窗口',
    price: 18,
    tags: ['咸香', '米饭'],
  ),
  CanteenDish(
    id: 'sample-yuxiang-pork',
    name: '鱼香肉丝',
    venue: _venueD,
    counter: '2 号窗口',
    price: 13,
    tags: ['酸甜', '微辣', '现炒'],
  ),
];

String canteenReviewKey(String dishId) => 'canteen.review.$dishId';

CanteenDishReview? decodeCanteenReview(Object? value) {
  if (value is! String) return null;
  try {
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic>) return null;
    final stars = decoded['stars'];
    final content = decoded['content'];
    if (stars is! int ||
        stars < 1 ||
        stars > 5 ||
        content is! String ||
        content.trim().isEmpty) {
      return null;
    }
    return (author: '我的本机评价', stars: stars, content: content);
  } on FormatException {
    return null;
  }
}

double? canteenAverageRating(List<CanteenDishReview> reviews) {
  if (reviews.isEmpty) return null;
  return reviews.fold<int>(0, (sum, review) => sum + review.stars) /
      reviews.length;
}
