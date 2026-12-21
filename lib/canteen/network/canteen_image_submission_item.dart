import 'canteen_content_fields.dart';

const canteenDishImageSubmissionLimit = 3;

class CanteenImageSubmissionItem {
  const CanteenImageSubmissionItem({
    this.id,
    this.dishId,
    this.dishName,
    this.windowId,
    this.windowName,
    this.canteenId,
    this.canteenName,
    this.campus,
    this.imageUrl,
    this.originalImageUrl,
    this.status,
    this.isDisplayed = false,
    this.adminNote,
    this.reviewedAt,
    this.createdAt,
    this.updatedAt,
  });

  factory CanteenImageSubmissionItem.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final dishId = json['dish_id'];
    final image = json['image'];
    String? thumbUrl;
    String? origUrl;
    if (image is Map<String, Object?>) {
      thumbUrl = readCanteenImageUrl(image['thumbnail_url']);
      origUrl = readCanteenImageUrl(image['original_url']);
    }
    return CanteenImageSubmissionItem(
      id: id is int && id > 0 ? id : null,
      dishId: dishId is int && dishId > 0 ? dishId : null,
      dishName: _text(json['dish_name']),
      windowId: _int(json['window_id']),
      windowName: _text(json['window_name']),
      canteenId: _int(json['canteen_id']),
      canteenName: _text(json['canteen_name']),
      campus: _int(json['campus']),
      imageUrl: thumbUrl ?? origUrl,
      originalImageUrl: origUrl ?? thumbUrl,
      status: _text(json['status'])?.toUpperCase(),
      isDisplayed: json['is_displayed'] == true,
      adminNote: _text(json['admin_note']),
      reviewedAt: readCanteenInstant(json['reviewed_at']),
      createdAt: readCanteenInstant(json['created_at']),
      updatedAt: readCanteenInstant(json['updated_at']),
    );
  }

  final int? id;
  final int? dishId;
  final String? dishName;
  final int? windowId;
  final String? windowName;
  final int? canteenId;
  final String? canteenName;
  final int? campus;
  final String? imageUrl;
  final String? originalImageUrl;
  final String? status;
  final bool isDisplayed;
  final String? adminNote;
  final DateTime? reviewedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static int? _int(Object? value) => value is int ? value : null;

  static String? _text(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }
}

typedef CanteenMyImageSubmissionsResult = ({
  List<CanteenImageSubmissionItem> items,
  bool hasMore,
});
