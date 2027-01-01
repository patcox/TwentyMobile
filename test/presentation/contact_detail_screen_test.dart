import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:pocketcrm/core/di/metadata_provider.dart';
import 'package:pocketcrm/core/di/providers.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/presentation/shared/address_tile.dart';
import 'package:pocketcrm/shared/widgets/custom_field_edit_dialog.dart';
import 'package:pocketcrm/domain/models/contact.dart';
import 'package:pocketcrm/l10n/app_localizations.dart';
import 'package:pocketcrm/presentation/contact_detail/contact_detail_screen.dart';
import 'package:pocketcrm/presentation/shared/skeleton_loading.dart';
import 'package:pocketcrm/presentation/shared/error_state_widget.dart';

import '../core/di/providers_test.mocks.dart';
import '../data/connectors/twenty_connector_test.mocks.dart';

class _FakeMetadata extends WorkspaceMetadata {
  _FakeMetadata(this.objects);
  final List<ObjectMetadata> objects;

  @override
  Future<List<ObjectMetadata>> build() async => objects;
}

void main() {
  group('ContactDetailScreen Tests', () {
    late MockCRMRepository mockCRMRepository;

    setUp(() {
      mockCRMRepository = MockCRMRepository();
    });

    Widget createWidgetUnderTest(String contactId, {List<ObjectMetadata>? metadata}) {
      return ProviderScope(
        overrides: [
          crmRepositoryProvider.overrideWith((ref) => Future.value(mockCRMRepository)),
          if (metadata != null)
            workspaceMetadataProvider.overrideWith(() => _FakeMetadata(metadata)),
          // The custom-field section reads the stored field choice (see edit_fields_sheet.dart).
          storageServiceProvider.overrideWithValue(MockStorageService()),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('en'),
            Locale('it'),
          ],
          locale: const Locale('en'),
          home: ContactDetailScreen(id: contactId),
        ),
      );
    }

    testWidgets('Renders skeleton loading while fetching contact detail', (WidgetTester tester) async {
      when(mockCRMRepository.getContactById('c-1')).thenAnswer((_) async {
        await Future.delayed(const Duration(seconds: 1));
        return Contact(id: 'c-1', firstName: 'John', lastName: 'Doe');
      });

      await tester.pumpWidget(createWidgetUnderTest('c-1'));

      expect(find.byType(DetailSkeleton), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('Renders contact information when loaded', (WidgetTester tester) async {
      final contact = Contact(
        id: 'c-1',
        firstName: 'Marco',
        lastName: 'Rossi',
        email: 'marco.rossi@example.com',
        phone: '+39 02 1234567',
        companyName: 'Acme Corp',
      );

      when(mockCRMRepository.getContactById('c-1')).thenAnswer((_) async => contact);
      when(mockCRMRepository.getNotesByContact('c-1')).thenAnswer((_) async => []);
      when(mockCRMRepository.getManualWorkflows(objectType: 'person')).thenAnswer((_) async => []);

      await tester.pumpWidget(createWidgetUnderTest('c-1'));
      await tester.pumpAndSettle();

      expect(find.text('Marco Rossi'), findsOneWidget);
      expect(find.text('Acme Corp'), findsOneWidget);
      expect(find.text('marco.rossi@example.com'), findsOneWidget);
      expect(find.text('+39 02 1234567'), findsOneWidget);
    });

    testWidgets('Shows the home address, and edits only what Twenty accepts', (WidgetTester tester) async {
      when(mockCRMRepository.getContactById('c-1')).thenAnswer(
        (_) async => Contact(
          id: 'c-1',
          firstName: 'Marco',
          lastName: 'Rossi',
          customFields: {
            'homeAddress': '1 Example St, Sampleton, TX 00000',
            'turningAge': 41,
            'nickname': 'Mac',
          },
        ),
      );
      when(mockCRMRepository.getNotesByContact('c-1')).thenAnswer((_) async => []);
      when(mockCRMRepository.getManualWorkflows(objectType: 'person')).thenAnswer((_) async => []);

      await tester.pumpWidget(createWidgetUnderTest('c-1', metadata: [
        ObjectMetadata.fromJson({
          'id': 'o',
          'nameSingular': 'person',
          'namePlural': 'people',
          'fields': [
            {'id': '1', 'name': 'homeAddress', 'label': 'Home address', 'type': 'TEXT', 'isUIReadOnly': true},
            {'id': '2', 'name': 'turningAge', 'label': 'Turning', 'type': 'NUMBER', 'isUIReadOnly': true},
            {'id': '3', 'name': 'nickname', 'label': 'Nickname', 'type': 'TEXT', 'isUIReadOnly': false},
          ],
        }),
      ]));
      await tester.pumpAndSettle();

      // Once, as an address, and not again among the custom fields.
      expect(find.text('Home address'), findsOneWidget);
      expect(find.widgetWithText(AddressTile, '1 Example St, Sampleton, TX 00000'), findsOneWidget);

      await tester.ensureVisible(find.text('Turning'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turning'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomFieldEditDialog), findsNothing);

      await tester.ensureVisible(find.text('Nickname'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nickname'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomFieldEditDialog), findsOneWidget);
    });

    testWidgets('Picks a select value in two taps, and ticks several tags', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final contact = Contact(
        id: 'c-1',
        firstName: 'Marco',
        lastName: 'Rossi',
        customFields: {
          'tier': 'ACTIVE',
          'tags': ['A', 'RETIRED'],
          'budget': {'amountMicros': 1000000, 'currencyCode': 'USD'},
        },
      );
      when(mockCRMRepository.getContactById('c-1')).thenAnswer((_) async => contact);
      when(mockCRMRepository.getNotesByContact('c-1')).thenAnswer((_) async => []);
      when(mockCRMRepository.getManualWorkflows(objectType: 'person')).thenAnswer((_) async => []);
      when(mockCRMRepository.getContacts()).thenAnswer((_) async => (contacts: [contact], endCursor: null, hasNextPage: false));
      when(mockCRMRepository.updateContact('c-1', customFields: anyNamed('customFields'))).thenAnswer((_) async => contact);

      Map<String, Object?> option(String value, String label, int position) =>
          {'value': value, 'label': label, 'position': position};
      await tester.pumpWidget(createWidgetUnderTest('c-1', metadata: [
        ObjectMetadata.fromJson({
          'id': 'o',
          'nameSingular': 'person',
          'namePlural': 'people',
          'fields': [
            {'id': '1', 'name': 'tier', 'label': 'Tier', 'type': 'SELECT', 'options': [option('DORMANT', 'Dormant', 1), option('ACTIVE', 'Active', 0)]},
            {'id': '2', 'name': 'tags', 'label': 'Tags', 'type': 'MULTI_SELECT', 'options': [option('A', 'Alpha', 0), option('B', 'Beta', 1)]},
            {'id': '3', 'name': 'budget', 'label': 'Budget', 'type': 'CURRENCY'},
          ],
        }),
      ]));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dormant'));
      await tester.pumpAndSettle();
      verify(mockCRMRepository.updateContact('c-1', customFields: {'tier': 'DORMANT'})).called(1);

      await tester.tap(find.text('Tier'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      verify(mockCRMRepository.updateContact('c-1', customFields: {'tier': null})).called(1);

      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      verify(mockCRMRepository.updateContact('c-1', customFields: {
        'tags': ['A', 'RETIRED', 'B'],
      })).called(1);

      // Choosing the value it already has saves nothing.
      await tester.tap(find.text('Tier'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Active').last);
      await tester.pumpAndSettle();

      // No editor for a type that text would overwrite.
      await tester.tap(find.text('Budget'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomFieldEditDialog), findsNothing);
      verifyNever(mockCRMRepository.updateContact('c-1', customFields: anyNamed('customFields')));
    });

    testWidgets('Leaves out an empty home address', (WidgetTester tester) async {
      when(mockCRMRepository.getContactById('c-1')).thenAnswer(
        (_) async => Contact(id: 'c-1', firstName: 'Marco', lastName: 'Rossi', customFields: {'homeAddress': ''}),
      );
      when(mockCRMRepository.getNotesByContact('c-1')).thenAnswer((_) async => []);
      when(mockCRMRepository.getManualWorkflows(objectType: 'person')).thenAnswer((_) async => []);

      await tester.pumpWidget(createWidgetUnderTest('c-1'));
      await tester.pumpAndSettle();
      expect(find.byType(AddressTile), findsNothing);
    });

    test('Maps gets an address on several lines as one search', () {
      expect(
        AddressTile.mapsUri('1 Example St\nSampleton, TX').queryParameters['q'],
        '1 Example St, Sampleton, TX',
      );
    });

    testWidgets('Header stays in place when switching tabs', (WidgetTester tester) async {
      // Tall enough for every tab to be shorter than the screen.
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      when(mockCRMRepository.getContactById('c-1')).thenAnswer(
        (_) async => Contact(id: 'c-1', firstName: 'Marco', lastName: 'Rossi'),
      );
      when(mockCRMRepository.getNotesByContact('c-1')).thenAnswer((_) async => []);
      when(mockCRMRepository.getManualWorkflows(objectType: 'person')).thenAnswer((_) async => []);

      await tester.pumpWidget(createWidgetUnderTest('c-1'));
      await tester.pumpAndSettle();
      final header = find.text('Marco Rossi');
      final top = tester.getTopLeft(header).dy;
      expect(top, lessThan(150));

      for (final tab in ['Notes', 'Tasks', 'Deals', 'Details']) {
        await tester.tap(find.textContaining(tab).first);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(header).dy, top, reason: 'on the $tab tab');
      }
    });

    testWidgets('Renders error state when contact fetch fails', (WidgetTester tester) async {
      when(mockCRMRepository.getContactById('c-1')).thenThrow(Exception('Contact not found'));

      await tester.pumpWidget(createWidgetUnderTest('c-1'));
      await tester.pumpAndSettle();

      expect(find.byType(ErrorStateWidget), findsOneWidget);
    });
  });
}
