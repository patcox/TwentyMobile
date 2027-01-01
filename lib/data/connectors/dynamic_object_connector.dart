import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:gql/language.dart' show parseString;
import 'package:pocketcrm/domain/models/dynamic_record.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/data/graphql/dynamic_query_builder.dart';

class DynamicObjectConnector {
  final GraphQLClient client;

  DynamicObjectConnector({required this.client});

  static bool _isPermissionDenied(OperationException? exception) {
    if (exception == null) return false;
    return exception.graphqlErrors.any((error) {
      final subCode = error.extensions?['subCode']?.toString().toUpperCase();
      final code = error.extensions?['code']?.toString().toUpperCase();
      return subCode == 'PERMISSION_DENIED' ||
          code == 'FORBIDDEN' ||
          error.message.toLowerCase().contains('permission');
    });
  }

  Future<QueryResult> _queryWithRelationFallback({
    required String Function(bool includeRelations) queryBuilder,
    required Map<String, dynamic> variables,
  }) async {
    final primaryResult = await client.query(
      QueryOptions(
        document: parseString(queryBuilder(true)),
        variables: variables,
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
    if (!primaryResult.hasException ||
        !_isPermissionDenied(primaryResult.exception)) {
      return primaryResult;
    }

    // Retry without RELATION fields so a single restricted relation does not
    // fail the entire list/detail view for API-key or restricted-role sessions.
    return client.query(
      QueryOptions(
        document: parseString(queryBuilder(false)),
        variables: variables,
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
  }

  /// Filter matching [search] against the record's name, or its first text
  /// field when it has no name.
  static Map<String, dynamic>? buildSearchFilter(
    ObjectMetadata metadata,
    String? search,
  ) {
    if (search == null || search.isEmpty) return null;
    final field =
        metadata.fields.where((f) => f.name == 'name').firstOrNull ??
        metadata.fields
            .where((f) => f.type.toUpperCase() == 'TEXT' && f.isActive)
            .firstOrNull;
    if (field == null) return null;

    if (field.type.toUpperCase() != 'FULL_NAME') {
      return {
        field.name: {'ilike': '%$search%'},
      };
    }
    // Every word has to match, so "pat cox" finds Pat Cox.
    final words = search.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return {
      'and': [
        for (final word in words)
          {
            'or': [
              {
                field.name: {
                  'firstName': {'ilike': '%$word%'},
                },
              },
              {
                field.name: {
                  'lastName': {'ilike': '%$word%'},
                },
              },
            ],
          },
      ],
    };
  }

  /// One page of a list saved in Twenty. The server applies the view's own
  /// filters and sorts; [filter] narrows them further.
  Future<
    ({
      List<DynamicRecord> records,
      int totalCount,
      String? endCursor,
      bool hasNextPage,
    })
  >
  getViewRecords(
    ObjectMetadata metadata, {
    required String viewId,
    required List<FieldMetadata> columns,
    Map<String, dynamic>? filter,
    int pageSize = 30,
    String? after,
  }) async {
    final result = await client.query(
      QueryOptions(
        document: parseString(
          DynamicQueryBuilder.buildViewQuery(metadata, columns),
        ),
        variables: {
          'viewId': viewId,
          'first': pageSize,
          'filter': ?filter,
          'after': ?after,
        },
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }

    final data = result.data?[metadata.namePlural] as Map<String, dynamic>?;
    if (data == null) throw Exception('Twenty returned no data for this list');
    final pageInfo = data['pageInfo'] as Map<String, dynamic>? ?? const {};
    final records = (data['edges'] as List? ?? const [])
        .map(
          (e) => DynamicRecord.fromTwenty(
            metadata.nameSingular,
            e['node'] as Map<String, dynamic>,
          ),
        )
        .toList();
    return (
      records: records,
      totalCount: data['totalCount'] as int? ?? records.length,
      endCursor: pageInfo['endCursor'] as String?,
      hasNextPage: pageInfo['hasNextPage'] as bool? ?? false,
    );
  }

  /// Every record of a saved view, with the given GraphQL [selection] (which
  /// must include `id`). Throws rather than return only part of the list.
  Future<List<Map<String, dynamic>>> getAllViewNodes(
    ObjectMetadata metadata, {
    required String viewId,
    required String selection,
    int pageSize = 100,
  }) async {
    final document = parseString(
      DynamicQueryBuilder.buildViewSelectionQuery(metadata, selection),
    );
    final nodes = <String, Map<String, dynamic>>{};
    String? after;
    while (true) {
      final result = await client.query(
        QueryOptions(
          document: document,
          variables: {'viewId': viewId, 'first': pageSize, 'after': ?after},
          fetchPolicy: FetchPolicy.networkOnly,
        ),
      );
      if (result.hasException) throw Exception(result.exception.toString());
      final data = result.data?[metadata.namePlural];
      final edges = data is Map ? data['edges'] : null;
      final totalCount = data is Map ? data['totalCount'] : null;
      if (edges is! List || totalCount is! int) {
        throw Exception('Twenty returned no data for this list');
      }
      for (final edge in edges) {
        final node = edge['node'] as Map<String, dynamic>;
        nodes[node['id'] as String] = node;
      }

      final pageInfo = data['pageInfo'] as Map? ?? const {};
      final next = pageInfo['endCursor'] as String?;
      if (pageInfo['hasNextPage'] != true) {
        if (nodes.length < totalCount) {
          throw Exception('The list changed while it was loading');
        }
        return nodes.values.toList();
      }
      if (next == null || next == after || edges.isEmpty) {
        throw Exception('Twenty stopped before the end of the list');
      }
      after = next;
    }
  }

  /// How many records match [filter] on the server, loaded or not.
  Future<int> countRecords(
    ObjectMetadata metadata, {
    Map<String, dynamic>? filter,
  }) async {
    final result = await client.query(
      QueryOptions(
        document: parseString(DynamicQueryBuilder.buildCountQuery(metadata)),
        variables: {'filter': ?filter},
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }
    return result.data?[metadata.namePlural]?['totalCount'] as int? ?? 0;
  }

  Future<({List<DynamicRecord> records, String? endCursor, bool hasNextPage})>
  getRecords(
    ObjectMetadata metadata, {
    String? search,
    int pageSize = 20,
    String? after,
  }) async {
    final filter = buildSearchFilter(metadata, search);

    final result = await _queryWithRelationFallback(
      queryBuilder: (includeRelations) => DynamicQueryBuilder.buildListQuery(
        metadata,
        includeRelations: includeRelations,
      ),
      variables: {
        'first': pageSize,
        'filter': ?filter,
        'after': ?after,
      },
    );
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }

    final data = result.data?[metadata.namePlural];
    final edges = data?['edges'] as List? ?? [];
    final pageInfo = data?['pageInfo'] as Map<String, dynamic>? ?? {};

    final records = edges
        .map((e) => DynamicRecord.fromTwenty(
              metadata.nameSingular,
              e['node'] as Map<String, dynamic>,
            ))
        .toList();

    return (
      records: records,
      endCursor: pageInfo['endCursor'] as String?,
      hasNextPage: pageInfo['hasNextPage'] as bool? ?? false,
    );
  }

  Future<DynamicRecord> getRecordById(ObjectMetadata metadata, String id) async {
    final result = await _queryWithRelationFallback(
      queryBuilder: (includeRelations) => DynamicQueryBuilder.buildDetailQuery(
        metadata,
        includeRelations: includeRelations,
      ),
      variables: {'id': id},
    );
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }

    final edges = result.data?[metadata.namePlural]?['edges'] as List? ?? [];
    if (edges.isEmpty) throw Exception('Record not found');

    return DynamicRecord.fromTwenty(
      metadata.nameSingular,
      edges.first['node'] as Map<String, dynamic>,
    );
  }

  Future<String> createRecord(ObjectMetadata metadata, Map<String, dynamic> data) async {
    final query = DynamicQueryBuilder.buildCreateMutation(metadata);
    final singularCapitalized = metadata.nameSingular[0].toUpperCase() + metadata.nameSingular.substring(1);
    
    final options = MutationOptions(
      document: parseString(query),
      variables: { 'input': data },
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final result = await client.mutate(options);
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }

    final mutationName = 'create$singularCapitalized';
    return result.data?[mutationName]?['id'] as String;
  }

  Future<String> updateRecord(ObjectMetadata metadata, String id, Map<String, dynamic> data) async {
    final query = DynamicQueryBuilder.buildUpdateMutation(metadata);
    final singularCapitalized = metadata.nameSingular[0].toUpperCase() + metadata.nameSingular.substring(1);
    
    final options = MutationOptions(
      document: parseString(query),
      variables: { 'id': id, 'input': data },
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final result = await client.mutate(options);
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }

    final mutationName = 'update$singularCapitalized';
    return result.data?[mutationName]?['id'] as String;
  }
}
