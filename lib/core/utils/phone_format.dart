import 'dart:ui';

import 'package:flutter/services.dart';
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

/// The country of the phone's region setting, or the US when it has none.
CountryCode defaultCountry([Locale? locale]) {
  final region = (locale ?? PlatformDispatcher.instance.locale).countryCode;
  return countryCodes.firstWhere(
    (c) => c.isoCode == region,
    orElse: () => countryCodes.firstWhere((c) => c.isoCode == 'US'),
  );
}

/// [phone] with a calling code in front, which it gets from [country] when it
/// has none. Twenty turns the rest into plain digits.
String withCallingCode(String phone, {CountryCode? country}) {
  final text = phone.trim();
  if (text.isEmpty || text.startsWith('+')) return text;
  if (text.startsWith('00')) return '+${text.substring(2)}';
  final dialCode = (country ?? defaultCountry()).dialCode;
  final digits = text.replaceAll(RegExp(r'\D'), '');
  if (dialCode == '+1' && _withoutUsPrefix(digits) != digits) return '+$text';
  return '$dialCode$text';
}

// US area codes never start with 1, so an 11th digit in front is the country.
String _withoutUsPrefix(String digits) =>
    digits.length == 11 && digits.startsWith('1') ? digits.substring(1) : digits;

/// Writes US numbers as (650) 555-0100 while they are typed.
class UsPhoneFormatter extends TextInputFormatter {
  const UsPhoneFormatter();

  static String format(String text) {
    final digits = _withoutUsPrefix(text.replaceAll(RegExp(r'\D'), ''));
    if (digits.length <= 3 || digits.length > 10) return digits;
    final area = '(${digits.substring(0, 3)}) ';
    if (digits.length <= 6) return '$area${digits.substring(3)}';
    return '$area${digits.substring(3, 6)}-${digits.substring(6)}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = format(newValue.text);
    final cursor = newValue.selection.end;
    if (cursor < 0) return TextEditingValue(text: text);

    // Keep the cursor in front of the same digits as before.
    final digitsAfter = newValue.text
        .substring(cursor)
        .replaceAll(RegExp(r'\D'), '')
        .length;
    var offset = text.length;
    for (var left = digitsAfter; offset > 0 && left > 0; offset--) {
      if (RegExp(r'\d').hasMatch(text[offset - 1])) left--;
    }
    // Step over punctuation, so that backspace always removes a digit.
    while (offset > 0 && !RegExp(r'\d').hasMatch(text[offset - 1])) {
      offset--;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
