/// A list saved in Twenty (a "view"): which object it shows and its columns.
///
/// Its filters and sorts stay on the server: Twenty applies them when a record
/// query carries the view's id, so the app never has to reimplement them.
class SavedView {
  final String id;
  final String name;
  final String objectMetadataId;
  final String? icon;
  final double position;

  /// The object's built-in "All ..." view rather than one the person made.
  final bool isIndex;

  /// Visible columns, as field metadata ids, in the order set in Twenty.
  final List<String> fieldIds;

  /// The field a board's columns stand for. Null for any other view.
  final String? boardFieldId;

  const SavedView({
    required this.id,
    required this.name,
    required this.objectMetadataId,
    this.icon,
    this.position = 0,
    this.isIndex = false,
    this.fieldIds = const [],
    this.boardFieldId,
  });

  /// View types that are a list of records. The others back record pages and
  /// dashboard widgets.
  static const _listTypes = {'TABLE', 'KANBAN', 'LIST', 'CALENDAR'};

  /// Parses a `getViews` entry, or returns null when it is not a list of
  /// records (page layouts and widgets).
  static SavedView? fromTwenty(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final objectMetadataId = json['objectMetadataId'];
    if (id is! String || name is! String || objectMetadataId is! String) {
      return null;
    }
    if (!_listTypes.contains(json['type']) ||
        json['isActive'] == false) {
      return null;
    }

    final columns = (json['viewFields'] as List? ?? const [])
        .whereType<Map>()
        .where(
          (f) =>
              f['isVisible'] == true &&
              f['isActive'] != false &&
              f['fieldMetadataId'] is String &&
              // A column of a related record, not of this one.
              f['relationTargetFieldMetadataId'] == null,
        )
        .toList()
      ..sort((a, b) => _number(a['position']).compareTo(_number(b['position'])));

    return SavedView(
      id: id,
      name: name,
      objectMetadataId: objectMetadataId,
      icon: json['icon'] as String?,
      position: _number(json['position']),
      isIndex: json['key'] == 'INDEX',
      boardFieldId: json['type'] == 'KANBAN'
          ? json['mainGroupByFieldMetadataId'] as String?
          : null,
      fieldIds: [for (final f in columns) f['fieldMetadataId'] as String],
    );
  }

  static double _number(Object? value) => value is num ? value.toDouble() : 0;
}
