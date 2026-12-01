import 'canteen_content_fields.dart';

typedef CanteenReplyPage = CanteenContentPage<CanteenReplyItem>;

const canteenReplyTextLimit = 3000;
const canteenReplyImageLimit = 3;

class CanteenReplyItem {
  const CanteenReplyItem({
    this.id,
    this.reviewId,
    this.parentReplyId,
    this.rootReplyId,
    this.isEnabled = false,
    this.isTombstone = false,
    this.content,
    this.authorNickname,
    this.authorUid,
    this.replyToNickname,
    this.likeCount,
    this.childReplyCount,
    this.createdAt,
    this.imageUrls = const [],
    this.imageKeys = const [],
    this.childPreview = const [],
  });

  factory CanteenReplyItem.fromJson(
    Map<String, Object?> json, {
    bool includeChildPreview = true,
  }) {
    final children = json['child_preview'];
    final author = json['author'];
    final images = json['images'];
    return CanteenReplyItem(
      id: _readId(json['id']),
      reviewId: _readId(json['review_id']),
      parentReplyId: _readId(json['parent_reply_id']),
      rootReplyId: _readId(json['root_reply_id']),
      isEnabled: json['is_enabled'] == true,
      isTombstone: json['tombstone'] == true,
      content: (json['content'] as String?)?.trim(),
      authorNickname: readCanteenAuthorNickname(author),
      authorUid: author is Map<String, Object?> ? _readId(author['uid']) : null,
      replyToNickname: readCanteenAuthorNickname(json['reply_to_author']),
      likeCount: json['like_count'] as int?,
      childReplyCount: json['child_reply_count'] as int?,
      createdAt: readCanteenInstant(json['created_at']),
      imageUrls: readCanteenContentImageUrls(images),
      imageKeys: [
        if (images is List<Object?>)
          for (final image in images.whereType<Map<String, Object?>>())
            if (image['key'] case final String key when key.trim().isNotEmpty)
              key,
      ],
      childPreview: [
        if (includeChildPreview && children is List<Object?>)
          for (final child
              in children.whereType<Map<String, Object?>>().take(3))
            CanteenReplyItem.fromJson(child, includeChildPreview: false),
      ],
    );
  }

  final int? id;
  final int? reviewId;
  final int? parentReplyId;
  final int? rootReplyId;
  final bool isEnabled;
  final bool isTombstone;
  final String? content;
  final String? authorNickname;
  final int? authorUid;
  final String? replyToNickname;
  final int? likeCount;
  final int? childReplyCount;
  final DateTime? createdAt;
  final List<String> imageUrls;
  final List<String> imageKeys;
  final List<CanteenReplyItem> childPreview;

  static int? _readId(Object? value) =>
      value is int && value > 0 ? value : null;
}
