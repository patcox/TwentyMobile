import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketcrm/shared/widgets/phone_input_field.dart';

void main() {
  Future<List<String?>> pump(WidgetTester tester, String? initial) async {
    final sent = <String?>[];
    var value = initial;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Form(
              autovalidateMode: AutovalidateMode.always,
              child: PhoneInputField(
                initialValue: value,
                onChanged: (v) {
                  sent.add(v);
                  setState(() => value = v);
                },
              ),
            ),
          ),
        ),
      ),
    );
    return sent;
  }

  String text(WidgetTester tester) =>
      tester.widget<EditableText>(find.byType(EditableText)).controller.text;

  testWidgets('an empty field starts in the US, with a US example', (
    tester,
  ) async {
    await pump(tester, null);
    expect(find.text('🇺🇸 +1'), findsOneWidget);
    expect(find.text('(650) 555-0100'), findsOneWidget);
    expect(find.textContaining('+39'), findsNothing);
  });

  testWidgets('a US number is formatted, and sent as plain digits', (
    tester,
  ) async {
    final sent = await pump(tester, '+16505550100');
    expect(text(tester), '(650) 555-0100');
    expect(sent, isEmpty);

    await tester.enterText(find.byType(TextField), '6505550199');
    await tester.pump();
    expect(text(tester), '(650) 555-0199');
    expect(sent.last, '+16505550199');
    expect(find.textContaining('Invalid'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    expect(sent.last, isNull);
  });

  testWidgets('other countries keep their own format', (tester) async {
    final sent = await pump(tester, '+39 02 1234567');
    expect(find.text('🇮🇹 +39'), findsOneWidget);
    expect(text(tester), '02 1234567');
    await tester.enterText(find.byType(TextField), '02 1234568');
    expect(sent.last, '+39021234568');
  });

  testWidgets('the picked country stays while typing', (tester) async {
    final sent = await pump(tester, '+16505550100');
    await tester.tap(find.text('🇺🇸 +1'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Canada');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Canada'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '4165550100');
    await tester.pump();
    expect(find.text('🇨🇦 +1'), findsOneWidget);
    expect(sent.last, '+14165550100');
  });

  testWidgets('the country box is as tall as the number field', (tester) async {
    await pump(tester, '+16505550100');
    final country = tester.getRect(find.byType(InputDecorator).first);
    final number = tester.getRect(find.byType(InputDecorator).last);
    expect(country.top, number.top);
    expect(country.height, number.height);
  });
}
