import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:mockito/mockito.dart';
import 'package:pocketcrm/core/di/contacts_sync_provider.dart';
import 'package:pocketcrm/core/di/dynamic_object_provider.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/data/connectors/dynamic_object_connector.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/domain/models/saved_view.dart';
import 'package:pocketcrm/domain/services/ios_contacts_provider_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/connectors/twenty_connector_test.mocks.dart';

class _FakeService extends IosContactsProviderService {
  final writes = <List<String>>[];
  bool enabled = false;

  @override
  Future<bool> setEnabled(bool value) async => enabled = value;

  @override
  Future<void> writeSnapshot(List<Map<String, Object>> people) async =>
      writes.add([for (final p in people) p['id'] as String]);

  @override
  Future<void> disableAndClear() async {
    enabled = false;
    writes.add([]);
  }
}

QueryResult _page(List<String> ids, {required int total, String? next}) =>
    QueryResult(
      options: QueryOptions(document: gql('{ x }')),
      source: QueryResultSource.network,
      data: {
        'people': {
          'totalCount': total,
          'pageInfo': {'hasNextPage': next != null, 'endCursor': next},
          'edges': [
            for (final id in ids)
              {
                'node': {'id': id},
              },
          ],
        },
      },
    );

QueryResult _failure() => QueryResult(
  options: QueryOptions(document: gql('{ x }')),
  source: QueryResultSource.network,
  exception: OperationException(
    graphqlErrors: const [GraphQLError(message: 'Limit reached')],
  ),
);

void main() {
  late MockGraphQLClient client;
  late _FakeService service;
  late ProviderContainer container;
  late List<FutureOr<QueryResult>> answers;
  late List<Map<String, dynamic>> asked;

  ContactsSync sync() => container.read(contactsSyncProvider.notifier);
  ContactsSyncState state() => container.read(contactsSyncProvider);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = MockGraphQLClient();
    service = _FakeService();
    answers = [];
    asked = [];
    when(client.query(any)).thenAnswer((invocation) async {
      asked.add((invocation.positionalArguments.first as QueryOptions).variables);
      return answers.removeAt(0);
    });
    final person = ObjectMetadata(
      id: 'o-person',
      nameSingular: 'person',
      namePlural: 'people',
    );
    container = ProviderContainer(
      overrides: [
        iosContactsServiceProvider.overrideWithValue(service),
        dynamicObjectConnectorProvider.overrideWith(
          (ref) async => DynamicObjectConnector(client: client),
        ),
        savedListsProvider.overrideWith(
          (ref) async => [
            for (final id in ['friends', 'club'])
              SavedList(
                view: SavedView(id: id, name: id, objectMetadataId: 'o-person'),
                object: person,
                columns: const [],
              ),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  test('writes every page of the chosen list and remembers it', () async {
    answers = [
      _page(['a', 'b'], total: 3, next: 'cursor'),
      _page(['c'], total: 3),
    ];
    await sync().enable('friends');

    expect(service.writes, [
      ['a', 'b', 'c'],
    ]);
    expect(asked.map((v) => v['viewId']), ['friends', 'friends']);
    expect(asked.last['after'], 'cursor');
    expect(service.enabled, isTrue);
    expect(state().enabled, isTrue);
    expect(state().syncedCount, 3);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(iosContactsListPrefKey), 'friends');
  });

  test('writes nothing when a later page fails', () async {
    answers = [_page(['a'], total: 2, next: 'cursor'), _failure()];
    await sync().enable('friends');

    expect(service.writes, isEmpty);
    expect(service.enabled, isFalse);
    expect(state().enabled, isFalse);
    expect(state().error, isNotNull);
  });

  test('writes nothing when people are missing from the answer', () async {
    answers = [_page(['a'], total: 5)];
    await sync().enable('friends');
    expect(service.writes, isEmpty);
    expect(state().error, isNotNull);
  });

  test('keeps the people in iOS when the list was deleted', () async {
    SharedPreferences.setMockInitialValues({
      iosContactsProviderEnabledPrefKey: true,
      iosContactsListPrefKey: 'deleted',
    });
    await sync().loadAndSync();
    expect(service.writes, isEmpty);
    expect(state().enabled, isTrue);
    expect(state().error, isNotNull);
  });

  test('an old "sync everyone" setting stays off until a list is chosen', () async {
    SharedPreferences.setMockInitialValues({
      iosContactsProviderEnabledPrefKey: true,
    });
    await sync().loadAndSync();
    expect(state().enabled, isFalse);
    expect(asked, isEmpty);
  });

  test('a sync still running at logout writes nothing', () async {
    final slow = Completer<QueryResult>();
    answers = [slow.future];
    final running = sync().enable('friends');
    await pumpEventQueue();
    sync().stop();
    slow.complete(_page(['a'], total: 1));
    await running;
    expect(service.writes, isEmpty);
    expect(state().enabled, isFalse);
  });

  test('turning it off empties the list in iOS', () async {
    answers = [_page(['a'], total: 1)];
    await sync().enable('friends');
    await sync().disable();
    expect(service.writes.last, isEmpty);
    expect(service.enabled, isFalse);
    expect(state().enabled, isFalse);
  });
}
