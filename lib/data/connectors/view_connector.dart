import 'package:gql/language.dart' show parseString;
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:pocketcrm/domain/models/saved_view.dart';

/// Reads the lists saved in Twenty from the metadata API.
class ViewConnector {
  final GraphQLClient client;

  ViewConnector({required this.client});

  static const String getViewsQuery = r'''
      query GetSavedViews {
        getViews {
          id
          name
          type
          key
          icon
          position
          isActive
          objectMetadataId
          mainGroupByFieldMetadataId
          viewFields {
            fieldMetadataId
            isVisible
            isActive
            position
            relationTargetFieldMetadataId
          }
        }
      }
    ''';

  Future<List<SavedView>> getSavedViews() async {
    final result = await client.query(
      QueryOptions(
        document: parseString(getViewsQuery),
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
    if (result.hasException) {
      throw Exception(result.exception.toString());
    }
    return (result.data?['getViews'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SavedView.fromTwenty)
        .nonNulls
        .toList()
      ..sort((a, b) {
        final byPosition = a.position.compareTo(b.position);
        return byPosition != 0 ? byPosition : a.name.compareTo(b.name);
      });
  }
}
