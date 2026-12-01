typedef CanteenContentPage<T> = ({
  List<T> items,
  int page,
  int pageSize,
  int total,
  int totalPages,
});

String? readCanteenAuthorNickname(Object? value) =>
    value is Map<String, Object?>
        ? (value['nickname'] as String?)?.trim()
        : null;

List<String> readCanteenContentImageUrls(Object? value) {
  if (value is! List<Object?>) return const [];
  return [
    for (final image in value)
      if (image is Map<String, Object?>)
        if ((readCanteenImageUrl(image['original_url']) ??
                readCanteenImageUrl(image['thumbnail_url']))
            case final url?)
          url,
  ];
}

String? readCanteenImageUrl(Object? value) {
  if (value is! String) return null;
  final url = Uri.tryParse(value.trim());
  if (url == null ||
      (url.scheme != 'http' && url.scheme != 'https') ||
      url.host.isEmpty) {
    return null;
  }
  return url.toString();
}

DateTime? readCanteenInstant(Object? value) {
  if (value is String) return DateTime.tryParse(value);
  if (value is! Map<String, Object?>) return null;
  final seconds = value['seconds'];
  final nanos = value['nanos'] ?? 0;
  if (seconds is! int ||
      nanos is! int ||
      seconds < -8640000000000 ||
      seconds > 8640000000000 ||
      nanos < 0 ||
      nanos >= 1000000000) {
    return null;
  }
  final millis = seconds * 1000 + nanos ~/ 1000000;
  return millis.abs() <= 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true)
      : null;
}
