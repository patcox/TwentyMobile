import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketcrm/core/di/providers.dart';
import 'package:pocketcrm/domain/models/contact.dart';
import 'package:pocketcrm/l10n/app_localizations.dart';
import 'package:pocketcrm/presentation/contacts/edit_contact_sheet.dart';

import '../data/connectors/twenty_connector_test.mocks.dart';

class _FakeContacts extends Contacts {
  _FakeContacts(this.saved);
  final List<({String? email, String? phone})> saved;

  @override
  Future<List<Contact>> build() async => [];

  @override
  Future<Contact> updateContact(
    String id, {
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? companyId,
    bool clearCompany = false,
    Map<String, dynamic>? customFields,
  }) async {
    saved.add((email: email, phone: phone));
    return Contact(id: id, firstName: firstName!, lastName: lastName!);
  }
}

void main() {
  Future<List<({String? email, String? phone})>> pump(
    WidgetTester tester,
    String? phone,
  ) async {
    final saved = <({String? email, String? phone})>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsProvider.overrideWith(() => _FakeContacts(saved)),
          isDemoModeProvider.overrideWith((ref) async => false),
          storageServiceProvider.overrideWithValue(MockStorageService()),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: EditContactSheet(
              contact: Contact(
                id: 'c-1',
                firstName: 'Jane',
                lastName: 'Doe',
                email: 'jane@example.com',
                phone: phone,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return saved;
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Save Changes'));
    await tester.pump();
  }

  testWidgets('a new last name leaves the phone and email alone', (
    tester,
  ) async {
    final saved = await pump(tester, '+16505550123');
    expect(find.text('(650) 555-0123'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'Smith');
    await save(tester);
    expect(saved, [(email: null, phone: null)]);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('no number saves no country code', (tester) async {
    final saved = await pump(tester, null);
    await save(tester);
    expect(saved, [(email: null, phone: null)]);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('clearing a field removes only that one', (tester) async {
    final saved = await pump(tester, '+16505550123');
    await tester.enterText(find.byType(TextField).last, '');
    await save(tester);
    expect(saved, [(email: null, phone: '')]);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a new number is saved as a US number', (tester) async {
    final saved = await pump(tester, null);
    await tester.enterText(find.byType(TextField).last, '6505550100');
    await save(tester);
    expect(saved, [(email: null, phone: '+16505550100')]);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
