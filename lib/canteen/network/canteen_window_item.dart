class CanteenWindowItem {
  const CanteenWindowItem({
    required this.id,
    required this.canteenId,
    required this.name,
    this.location,
    this.description,
    this.isEnabled,
    this.sortOrder,
  });

  factory CanteenWindowItem.fromJson(Map<String, Object?> json) {
    if (json
        case {
          'id': int id,
          'canteen_id': int canteenId,
          'name': String name,
        }) {
      return CanteenWindowItem(
        id: id,
        canteenId: canteenId,
        name: name,
        location: json['location'] as String?,
        description: json['description'] as String?,
        isEnabled: json['is_enabled'] as bool?,
        sortOrder: json['sort_order'] as int?,
      );
    }

    throw const FormatException('窗口数据缺少有效的 ID、所属食堂 ID 或名称');
  }

  final int id;
  final int canteenId;
  final String name;
  final String? location;
  final String? description;
  final bool? isEnabled;
  final int? sortOrder;
}
