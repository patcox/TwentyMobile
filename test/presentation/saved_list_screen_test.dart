import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:mockito/mockito.dart';
import 'package:pocketcrm/core/di/dynamic_object_provider.dart';
import 'package:pocketcrm/core/di/providers.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/domain/models/company.dart';
import 'package:pocketcrm/data/connectors/dynamic_object_connector.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/domain/models/metadata/field_option.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/domain/models/saved_view.dart';
import 'package:pocketcrm/presentation/lists/saved_list_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/di/providers_test.mocks.dart';
import '../data/connectors/twenty_connector_test.mocks.dart';
import '../helpers/localized_app.dart';

void main() {
  testWidgets('shows a list, then narrows it by option and by search', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final circle = FieldMetadata(
      id: 'f-circle',
      name: 'circle',
      label: 'Circle',
      type: 'SELECT',
      options: const [
        FieldOption(value: 'CLOSE', label: 'Close friends'),
        FieldOption(value: 'FAMILY', label: 'Family'),
      ],
    );
    final person = ObjectMetadata(
      id: 'o-person',
      nameSingular: 'person',
      namePlural: 'people',
      fields: [
        FieldMetadata(id: 'f-name', name: 'name', type: 'FULL_NAME'),
        circle,
      ],
    );

    final asked = <Map<String, dynamic>>[];
    final client = MockGraphQLClient();
    when(client.query(any)).thenAnswer((invocation) async {
      final options = invocation.positionalArguments.first as QueryOptions;
      asked.add(options.variables);
      final people = [
        ('p1', 'Ada', 'CLOSE'),
        if (options.variables['filter'] == null) ('p2', 'Grace', 'FAMILY'),
      ];
      return QueryResult(
        options: options,
        source: QueryResultSource.network,
        data: {
          'people': {
            'totalCount': people.length,
            'pageInfo': {'hasNextPage': false, 'endCursor': null},
            'edges': [
              for (final (id, name, circle) in people)
                {
                  'node': {
                    'id': id,
                    'name': {'firstName': name, 'lastName': 'Example'},
                    'circle': circle,
                  },
                },
            ],
          },
        },
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dynamicObjectConnectorProvider.overrideWith(
            (ref) async => DynamicObjectConnector(client: client),
          ),
          savedListsProvider.overrideWith(
            (ref) async => [
              SavedList(
                view: const SavedView(
                  id: 'v1',
                  name: 'Birthdays',
                  objectMetadataId: 'o-person',
                ),
                object: person,
                columns: [circle],
              ),
            ],
          ),
        ],
        child: localizedTestApp(home: const SavedListScreen(viewId: 'v1')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Birthdays'), findsOneWidget);
    expect(find.text('Ada Example'), findsOneWidget);
    expect(find.text('Grace Example'), findsOneWidget);
    expect(find.text('Close friends'), findsOneWidget);
    expect(asked.single['viewId'], 'v1');

    await tester.tap(find.text('Circle'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Close friends'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Grace Example'), findsNothing);
    expect('${asked.last['filter']}', contains('circle: {in: [CLOSE]}'));

    await tester.enterText(find.byType(TextField), 'ada');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect('${asked.last['filter']}', contains('%ada%'));
    expect('${asked.last['filter']}', contains('CLOSE'));
  });

  testWidgets('a board filters by column in one tap and moves a record', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final tier = FieldMetadata(
      id: 'f-tier',
      name: 'tier',
      label: 'Tier',
      type: 'SELECT',
      options: const [
        FieldOption(value: 'ACTIVE', label: 'Active'),
        FieldOption(value: 'DORMANT', label: 'Dormant', position: 1),
      ],
    );
    final company = ObjectMetadata(
      id: 'o-company',
      nameSingular: 'company',
      namePlural: 'companies',
      fields: [tier],
    );
    final view = SavedView.fromTwenty({
      'id': 'board',
      'name': 'Triage',
      'type': 'KANBAN',
      'objectMetadataId': 'o-company',
      'mainGroupByFieldMetadataId': 'f-tier',
    })!;
    final lists = resolveSavedLists([view], [company]);
    expect(lists.single.columns, [tier]);

    final asked = <Map<String, dynamic>>[];
    final client = MockGraphQLClient();
    when(client.query(any)).thenAnswer((invocation) async {
      final options = invocation.positionalArguments.first as QueryOptions;
      asked.add(options.variables);
      return QueryResult(
        options: options,
        source: QueryResultSource.network,
        data: {
          'companies': {
            'totalCount': 1,
            'pageInfo': {'hasNextPage': false, 'endCursor': null},
            'edges': [
              {
                'node': {'id': 'h1', 'name': 'The Examples', 'tier': 'ACTIVE'},
              },
            ],
          },
        },
      );
    });
    final repo = MockCRMRepository();
    final household = Company(id: 'h1', name: 'The Examples');
    when(repo.getCompanies()).thenAnswer(
      (_) async =>
          (companies: [household], endCursor: null, hasNextPage: false),
    );
    when(
      repo.updateCompany('h1', customFields: anyNamed('customFields')),
    ).thenAnswer((_) async => household);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          crmRepositoryProvider.overrideWith((ref) => Future.value(repo)),
          storageServiceProvider.overrideWithValue(MockStorageService()),
          dynamicObjectConnectorProvider.overrideWith(
            (ref) async => DynamicObjectConnector(client: client),
          ),
          savedListsProvider.overrideWith((ref) async => lists),
        ],
        child: localizedTestApp(home: const SavedListScreen(viewId: 'board')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Active'));
    await tester.pumpAndSettle();
    expect('${asked.last['filter']}', contains('tier: {in: [ACTIVE]}'));

    final before = asked.length;
    await tester.tap(find.byTooltip('Tier'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Dormant'));
    await tester.pumpAndSettle();
    verify(
      repo.updateCompany('h1', customFields: {'tier': 'DORMANT'}),
    ).called(1);
    expect(asked.length, before + 1, reason: 'the list reloads');
  });
}
