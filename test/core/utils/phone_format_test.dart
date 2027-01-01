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
}
