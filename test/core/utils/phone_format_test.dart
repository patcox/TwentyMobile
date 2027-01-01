import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketcrm/core/utils/phone_format.dart';

void main() {
  test('US numbers, however they are written', () {
    for (final number in [
      '+16505550100',
      '6505550100',
      '16505550100',
      '+1 650-555-0100',
      '(650) 555-0100',
    ]) {
      expect(formatPhone(number), '(650) 555-0100', reason: number);
    }
  });

  test('other countries keep their code in front', () {
    expect(formatPhone('+442079460000'), '+44 2079460000');
    expect(formatPhone('+44 20 7946 0000'), '+44 20 7946 0000');
    expect(formatPhone('+3510000000'), '+351 0000000');
  });

  test('anything else is left as it is', () {
    for (final text in ['', '911', '650-555-0100 x12', '5550100']) {
      expect(formatPhone(text), text);
    }
  });

  test('the country comes from the region, and is the US without one', () {
    expect(defaultCountry(const Locale('en', 'US')).isoCode, 'US');
    expect(defaultCountry(const Locale('it', 'IT')).isoCode, 'IT');
    expect(defaultCountry(const Locale('en')).isoCode, 'US');
    expect(defaultCountry(const Locale('en', 'ZZ')).isoCode, 'US');
  });

  test('numbers without a calling code get one', () {
    final italy = defaultCountry(const Locale('it', 'IT'));
    expect(withCallingCode('(650) 555-0100'), '+1(650) 555-0100');
    expect(withCallingCode('1 650 555 0100'), '+1 650 555 0100');
    expect(withCallingCode('02 1234567', country: italy), '+3902 1234567');
    expect(withCallingCode('+39 02 1234567'), '+39 02 1234567');
    expect(withCallingCode('0039021234567'), '+39021234567');
    expect(withCallingCode(' '), '');
  });

  group('typing a US number', () {
    TextEditingValue at(String text, int cursor) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
    TextEditingValue edit(TextEditingValue value) =>
        const UsPhoneFormatter().formatEditUpdate(value, value);

    test('formats digit by digit, with the cursor at the end', () {
      var value = at('', 0);
      final seen = <String>[];
      for (final digit in '6505550100'.split('')) {
        value = edit(at('${value.text}$digit', value.text.length + 1));
        expect(value.selection.end, value.text.length);
        seen.add(value.text);
      }
      expect(seen, [
        '6', '65', '650', '(650) 5', '(650) 55', '(650) 555',
        '(650) 555-0', '(650) 555-01', '(650) 555-010', '(650) 555-0100',
      ]);
    });

    test('a pasted number loses its country code', () {
      expect(edit(at('+1 650.555.0100', 15)).text, '(650) 555-0100');
    });

    test('deleting in the middle keeps the cursor there', () {
      // The second 5 was removed from (650) 555-0100.
      expect(edit(at('(650) 55-0100', 7)), at('(650) 550-100', 7));
      // Only the dash was removed: step over it, so the next one is a digit.
      expect(edit(at('(650) 5550100', 9)), at('(650) 555-0100', 9));
    });
  });
}
