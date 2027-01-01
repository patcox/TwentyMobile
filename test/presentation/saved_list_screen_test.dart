import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:mockito/mockito.dart';
import 'package:pocketcrm/core/di/dynamic_object_provider.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/data/connectors/dynamic_object_connector.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/domain/models/metadata/field_option.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/domain/models/saved_view.dart';
import 'package:pocketcrm/presentation/lists/saved_list_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}
