class CanteenWishItem {
  const CanteenWishItem({
    this.id,
    this.title,
    this.description,
    this.status,
    this.adminNote,
  });

  factory CanteenWishItem.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    return CanteenWishItem(
      id: id is int && id > 0 ? id : null,
      title: _text(json['title']),
      description: _text(json['description']),
      status: _text(json['status'])?.toUpperCase(),
      adminNote: _text(json['admin_note']),
    );
  }

  final int? id;
  final String? title;
  final String? description;
  final String? status;
  final String? adminNote;

  static String? _text(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }
}

typedef CanteenMyWishesResult = ({
  List<CanteenWishItem> items,
  bool hasMore,
});
