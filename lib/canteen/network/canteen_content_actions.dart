import 'canteen_content_fields.dart';

enum CanteenContentTarget {
  review('reviews', 'REVIEW'),
  reply('replies', 'REPLY');

  const CanteenContentTarget(this.path, this.wireType);
  final String path;
  final String wireType;
}

enum CanteenReportReason {
  spam('SPAM', '垃圾广告'),
  inappropriate('INAPPROPRIATE', '不适宜内容'),
  harassment('HARASSMENT', '骚扰或攻击'),
  falseInformation('FALSE_INFORMATION', '虚假信息'),
  other('OTHER', '其他');

  const CanteenReportReason(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

typedef CanteenLikeResult = ({bool liked, int count});
typedef CanteenLikeStates = ({Set<int> reviews, Set<int> replies});

class CanteenAccount {
  const CanteenAccount({required this.uid, this.nickname, this.avatarUrl});

  factory CanteenAccount.fromJson(Map<String, Object?> json) {
    final uid = json['uid'];
    if (uid is! int || uid < 1) {
      throw const FormatException('食堂用户资料缺少有效 UID');
    }
    return CanteenAccount(
      uid: uid,
      nickname: readCanteenAuthorNickname(json),
      avatarUrl: readCanteenImageUrl(json['avatar']),
    );
  }

  final int uid;
  final String? nickname;
  final String? avatarUrl;
}
