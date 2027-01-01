import 'package:pocketcrm/core/data/country_codes.dart';

/// A phone number for reading, not for dialing: (650) 555-0100 for US numbers,
/// and the country code in front for the others.
String formatPhone(String phone) {
  final raw = phone.trim();
  final compact = raw.replaceAll(RegExp(r'[\s().\-]'), '');
  final us = RegExp(
    r'^(?:\+1|1)?([2-9]\d{2})([2-9]\d{2})(\d{4})$',
  ).firstMatch(compact);
  if (us != null) return '(${us[1]}) ${us[2]}-${us[3]}';

  if (!RegExp(r'^\+\d+$').hasMatch(compact)) return raw;
  for (var length = 4; length >= 2; length--) {
    if (compact.length <= length) continue;
    final code = compact.substring(0, length);
    if (countryCodes.any((c) => c.dialCode == code)) {
      return '$code ${raw.startsWith(code) ? raw.substring(length).trim() : compact.substring(length)}';
    }
  }
  return raw;
}
