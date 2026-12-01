class CanteenTagItem {
  const CanteenTagItem({
    this.id,
    this.name,
    this.groupId,
    this.groupName,
    this.groupSortOrder,
    this.sortOrder,
    this.isEnabled = false,
  });

  factory CanteenTagItem.fromJson(Map<String, Object?> json) {
    final name = (json['name'] as String?)?.trim();
    final groupName = (json['group_name'] as String?)?.trim();
    return CanteenTagItem(
      id: json['id'] as int?,
      name: name == null || name.isEmpty ? null : name,
      groupId: json['group_id'] as int?,
      groupName: groupName == null || groupName.isEmpty ? null : groupName,
      groupSortOrder: json['group_sort_order'] as int?,
      sortOrder: json['sort_order'] as int?,
      isEnabled: (json['is_enabled'] as bool?) ?? false,
    );
  }

  final int? id;
  final String? name;
  final int? groupId;
  final String? groupName;
  final int? groupSortOrder;
  final int? sortOrder;
  final bool isEnabled;
}
