import 'package:intl/intl.dart';
import 'package:pocketcrm/core/utils/phone_format.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';

/// Readable text for a field value as Twenty returns it: option labels instead
/// of their codes, and dates in words. Null when there is nothing to show.
String? formatFieldValue(
  FieldMetadata field,
  Object? value, {
  String? locale,
  DateTime? now,
}) {
  if (value == null) return null;

  String optionLabel(Object? code) {
    final option = field.options.where((o) => o.value == code).firstOrNull;
    return option == null || option.label.isEmpty ? '$code' : option.label;
  }

  switch (field.type.toUpperCase()) {
    case 'SELECT':
      return optionLabel(value);
    case 'MULTI_SELECT':
      if (value is! List || value.isEmpty) return null;
      return value.map(optionLabel).join(', ');
    case 'DATE':
      // A calendar day, not an instant: converting it to local time could
      // show the day before.
      final day = DateTime.tryParse('$value'.split('T').first);
      return day == null ? '$value' : _formatDay(day, locale, now);
    case 'DATE_TIME':
      final instant = DateTime.tryParse('$value')?.toLocal();
      return instant == null ? '$value' : _formatDay(instant, locale, now);
    case 'PHONES':
      final number = value is Map ? value['primaryPhoneNumber'] : null;
      if (number is! String || number.isEmpty) return null;
      final code = number.startsWith('+')
          ? ''
          : (value as Map)['primaryPhoneCallingCode'] ?? '';
      return formatPhone('$code$number');
    case 'NUMBER':
      if (value is double && value == value.roundToDouble()) {
        return value.toInt().toString();
      }
      return '$value';
  }

  if (value is Map) {
    final parts = value.entries
        .where((e) => e.key != '__typename' && e.key != 'id')
        .map((e) => e.value)
        .whereType<String>()
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty);
    return parts.isEmpty ? null : parts.join(' ');
  }
  final text = '$value'.trim();
  return text.isEmpty ? null : text;
}

/// Leaves the year out for dates within about the next year, where it is clear.
String _formatDay(DateTime day, String? locale, DateTime? now) {
  final today = now ?? DateTime.now();
  final start = DateTime(today.year, today.month, today.day);
  final days = day.difference(start).inDays;
  return days >= 0 && days < 360
      ? DateFormat.MMMd(locale).format(day)
      : DateFormat.yMMMd(locale).format(day);
}

/// Columns that say how a record got into Twenty, not who or what it is.
const _bookkeepingFields = {
  'createdAt',
  'createdBy',
  'updatedAt',
  'updatedBy',
  'deletedAt',
};

/// One line that sums up a record: the first [max] filled [columns].
///
/// Numbers and yes/no fields carry their label, since a bare "45" or "true"
/// says nothing on its own.
String summarizeColumns(
  List<FieldMetadata> columns,
  Map<String, dynamic> data, {
  int max = 4,
  String? locale,
  DateTime? now,
}) {
  final parts = <String>[];
  for (final field in columns) {
    if (parts.length == max) break;
    if (field.name == 'name' || _bookkeepingFields.contains(field.name)) {
      continue;
    }
    final value = data[field.name];
    final label = field.label ?? field.name;
    if (field.type.toUpperCase() == 'BOOLEAN') {
      if (value == true) parts.add(label);
      continue;
    }
    final text = formatFieldValue(field, value, locale: locale, now: now);
    if (text == null) continue;
    parts.add(field.type.toUpperCase() == 'NUMBER' ? '$label $text' : text);
  }
  return parts.join(' · ');
}
