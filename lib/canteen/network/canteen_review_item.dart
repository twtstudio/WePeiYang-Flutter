import 'canteen_content_fields.dart';

const canteenReviewContentLimit = 3000;

class CanteenReviewItem {
  const CanteenReviewItem({
    this.id,
    this.dishId,
    this.score,
    this.content,
    this.isEnabled = false,
    this.likeCount,
    this.replyCount,
    this.createdAt,
    this.updatedAt,
    this.authorNickname,
    this.authorAvatarUrl,
    this.imageUrls = const [],
  });

  factory CanteenReviewItem.fromJson(Map<String, Object?> json) {
    final score = json['score'] as int?;
    final author = json['author'];
    return CanteenReviewItem(
      id: json['id'] as int?,
      dishId: json['dish_id'] as int?,
      score: score != null && score >= 1 && score <= 5 ? score : null,
      content: (json['content'] as String?)?.trim(),
      isEnabled: (json['is_enabled'] as bool?) ?? false,
      likeCount: json['like_count'] as int?,
      replyCount: json['reply_count'] as int?,
      createdAt: readCanteenInstant(json['created_at']),
      updatedAt: readCanteenInstant(json['updated_at']),
      authorNickname: readCanteenAuthorNickname(author),
      authorAvatarUrl: author is Map<String, Object?>
          ? readCanteenImageUrl(author['avatar'])
          : null,
      imageUrls: readCanteenContentImageUrls(json['images']),
    );
  }

  final int? id;
  final int? dishId;
  final int? score;
  final String? content;
  final bool isEnabled;
  final int? likeCount;
  final int? replyCount;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? authorNickname;
  final String? authorAvatarUrl;
  final List<String> imageUrls;
}

typedef CanteenReviewPage = CanteenContentPage<CanteenReviewItem>;
