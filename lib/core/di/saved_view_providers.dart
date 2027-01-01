import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:pocketcrm/core/di/dynamic_object_provider.dart';
import 'package:pocketcrm/core/di/metadata_provider.dart';
import 'package:pocketcrm/core/di/providers.dart';
import 'package:pocketcrm/core/network/custom_http_client.dart';
import 'package:pocketcrm/data/connectors/dynamic_object_connector.dart';
import 'package:pocketcrm/data/connectors/view_connector.dart';
import 'package:pocketcrm/domain/models/dynamic_record.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/domain/models/saved_view.dart';

/// A saved view together with the object and columns it refers to.
class SavedList {
  final SavedView view;
  final ObjectMetadata object;
  final List<FieldMetadata> columns;

  const SavedList({
    required this.view,
    required this.object,
    required this.columns,
  });

  String get id => view.id;

  /// The field whose options are the columns of a board.
  FieldMetadata? get boardField => view.boardFieldId == null
      ? null
      : filterableFields(
          object,
        ).where((f) => f.id == view.boardFieldId).firstOrNull;

  /// Twenty names the built-in view with a template ("All {objectLabelPlural}").
  String get name => view.isIndex
      ? (object.labelPlural ?? object.namePlural)
      : view.name;
}

final viewConnectorProvider = FutureProvider<ViewConnector>((ref) async {
  final storage = ref.watch(storageServiceProvider);
  final instanceUrl = await storage.read(key: 'instance_url');
  if (instanceUrl == null) throw Exception('Not authenticated');

  final link = AuthLink(
    // Read on every request: the token can be refreshed in the meantime.
    getToken: () async => 'Bearer ${await storage.read(key: 'api_token')}',
  ).concat(
    HttpLink(
      '$instanceUrl/metadata',
      httpClient: TimeoutHttpClient(
        timeoutDuration: const Duration(seconds: 30),
      ),
    ),
  );
  return ViewConnector(
    client: GraphQLClient(link: link, cache: GraphQLCache()),
  );
});

/// Every list saved in Twenty that this app can open.
final savedListsProvider = FutureProvider<List<SavedList>>((ref) async {
  final objects = await ref.watch(workspaceMetadataProvider.future);
  final connector = await ref.watch(viewConnectorProvider.future);
  return resolveSavedLists(await connector.getSavedViews(), objects);
});

/// Pairs [views] with their objects, dropping the ones on objects that have no
/// record page in this app (inbox threads, dashboards, tasks and the like).
List<SavedList> resolveSavedLists(
  List<SavedView> views,
  List<ObjectMetadata> objects,
) {
  final byId = {for (final object in objects) object.id: object};
  final lists = <SavedList>[];
  for (final view in views) {
    final object = byId[view.objectMetadataId];
    if (object == null) continue;
    if (!object.isCustom &&
        object.nameSingular != 'person' &&
        object.nameSingular != 'company') {
      continue;
    }
    final fields = {for (final field in object.fields) field.id: field};
    lists.add(
      SavedList(
        view: view,
        object: object,
        columns: [
          // Needed to know which column a record is in.
          for (final id in {?view.boardFieldId, ...view.fieldIds}) ?fields[id],
        ],
      ),
    );
  }
  return lists;
}

/// The lists the person saved for one object, in Twenty's order.
final savedListsForObjectProvider = Provider.family<List<SavedList>, String>((
  ref,
  nameSingular,
) {
  final lists = ref.watch(savedListsProvider).valueOrNull ?? const [];
  return [
    for (final list in lists)
      if (list.object.nameSingular == nameSingular && !list.view.isIndex) list,
  ];
});

/// The built-in list of every record of an object.
final indexListProvider = Provider.family<SavedList?, String>((
  ref,
  nameSingular,
) {
  final lists = ref.watch(savedListsProvider).valueOrNull ?? const [];
  return lists
      .where((l) => l.object.nameSingular == nameSingular && l.view.isIndex)
      .firstOrNull;
});

/// Whether an object's screen has any lists or filters to offer.
final hasObjectListsProvider = Provider.family<bool, String>(
  (ref, nameSingular) =>
      ref.watch(savedListsForObjectProvider(nameSingular)).isNotEmpty ||
      filterableFields(
        ref.watch(indexListProvider(nameSingular))?.object,
      ).isNotEmpty,
);

/// Options ticked per SELECT / MULTI_SELECT field, by saved list id.
final optionFiltersProvider =
    StateProvider.family<Map<String, Set<String>>, String>(
      (ref, key) => const {},
    );

/// The fields a list can be narrowed by: those with options to choose from.
List<FieldMetadata> filterableFields(ObjectMetadata? object) => [
  for (final field in object?.fields ?? const <FieldMetadata>[])
    if (field.isActive &&
        field.options.isNotEmpty &&
        const {'SELECT', 'MULTI_SELECT'}.contains(field.type.toUpperCase()))
      field,
];

/// Turns ticked options into a Twenty record filter: any of the options within
/// a field, and every field at once. Null when nothing is ticked.
Map<String, dynamic>? buildOptionFilter(
  ObjectMetadata? object,
  Map<String, Set<String>> selected,
) {
  final conditions = [
    for (final field in filterableFields(object))
      if (selected[field.name]?.isNotEmpty ?? false)
        {
          field.name: {
            field.type.toUpperCase() == 'MULTI_SELECT' ? 'containsAny' : 'in':
                selected[field.name]!.toList(),
          },
        },
  ];
  return conditions.isEmpty ? null : {'and': conditions};
}

/// Number of records of an object that match a search, loaded or not.
final recordCountProvider = FutureProvider.autoDispose
    .family<int, ({String object, String search})>((ref, query) async {
      final objects = await ref.watch(workspaceMetadataProvider.future);
      final object = objects.firstWhere((o) => o.nameSingular == query.object);
      final connector = await ref.watch(dynamicObjectConnectorProvider.future);
      return connector.countRecords(
        object,
        filter: DynamicObjectConnector.buildSearchFilter(object, query.search),
      );
    });

class SavedListPage {
  final List<DynamicRecord> records;
  final int totalCount;
  final String? endCursor;
  final bool hasNextPage;

  const SavedListPage({
    required this.records,
    required this.totalCount,
    this.endCursor,
    this.hasNextPage = false,
  });
}

/// The records of one saved list, loaded page by page.
class SavedListRecords
    extends AutoDisposeFamilyAsyncNotifier<SavedListPage, String> {
  static const pageSize = 30;

  String _search = '';
  bool _isLoadingMore = false;

  /// Bumped on every reload, so a slow answer to an older search is ignored.
  int _generation = 0;

  @override
  Future<SavedListPage> build(String arg) {
    ref.listen(optionFiltersProvider(arg), (_, _) => _reload());
    return _fetch();
  }

  Future<SavedList> _list() async {
    final lists = await ref.read(savedListsProvider.future);
    return lists.firstWhere(
      (list) => list.id == arg,
      orElse: () => throw Exception('This list no longer exists in Twenty'),
    );
  }

  Future<SavedListPage> _fetch({
    String? after,
    int pageSize = SavedListRecords.pageSize,
  }) async {
    final list = await _list();
    final connector = await ref.read(dynamicObjectConnectorProvider.future);
    final conditions = [
      ?DynamicObjectConnector.buildSearchFilter(list.object, _search),
      ?buildOptionFilter(list.object, ref.read(optionFiltersProvider(arg))),
    ];
    final page = await connector.getViewRecords(
      list.object,
      viewId: arg,
      columns: list.columns,
      filter: conditions.isEmpty ? null : {'and': conditions},
      pageSize: pageSize,
      after: after,
    );
    return SavedListPage(
      records: page.records,
      totalCount: page.totalCount,
      endCursor: page.endCursor,
      hasNextPage: page.hasNextPage,
    );
  }

  Future<void> search(String query) {
    _search = query.trim();
    return _reload();
  }

  Future<void> _reload() async {
    state = const AsyncValue.loading();
    await refresh();
  }

  /// Fetches again what is on screen, without a loading state.
  Future<void> refresh() async {
    final generation = ++_generation;
    final loaded = state.valueOrNull?.records.length ?? 0;
    final next = await AsyncValue.guard(
      () => _fetch(pageSize: loaded.clamp(pageSize, 200)),
    );
    if (generation == _generation) state = next;
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (_isLoadingMore || current == null || !current.hasNextPage) return;
    _isLoadingMore = true;
    final generation = _generation;
    try {
      final next = await _fetch(after: current.endCursor);
      if (generation != _generation) return;
      state = AsyncValue.data(
        SavedListPage(
          records: [...current.records, ...next.records],
          totalCount: next.totalCount,
          endCursor: next.endCursor,
          hasNextPage: next.hasNextPage,
        ),
      );
    } catch (_) {
      // Keep what is on screen; scrolling again retries.
    } finally {
      _isLoadingMore = false;
    }
  }
}

final savedListRecordsProvider = AsyncNotifierProvider.autoDispose
    .family<SavedListRecords, SavedListPage, String>(SavedListRecords.new);
