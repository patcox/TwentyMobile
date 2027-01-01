import 'package:gql/language.dart' show parseString;
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:pocketcrm/core/utils/phone_format.dart';
import 'package:pocketcrm/data/connectors/base_graphql_connector.dart';
import 'package:pocketcrm/domain/models/contact.dart';
import 'package:pocketcrm/data/graphql/crm_queries.dart';

class TwentyContactRepository {
  final BaseGraphQLConnector _base;

  TwentyContactRepository(this._base);

  Future<({List<Contact> contacts, String? endCursor, bool hasNextPage})>
  getContacts({String? search, int pageSize = 20, String? after}) async {
    final String query = getContactsQuery(_base.customFields['person']?.join('\n              ') ?? '');

    final words = (search ?? '').split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final conditions = [
      // Every word has to match, so "pat cox" finds Pat Cox.
      for (final word in words)
        {
          'or': [
            {
              'name': {
                'firstName': {'ilike': '%$word%'},
              },
            },
            {
              'name': {
                'lastName': {'ilike': '%$word%'},
              },
            },
          ],
        },
    ];

    final QueryOptions options = QueryOptions(
      document: parseString(query),
      variables: {
        'first': pageSize,
        if (conditions.isNotEmpty) 'filter': {'and': conditions},
        'after': ?after,
      },
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final QueryResult result = await _base.queryWithRefresh(options);
    _base.handleResultException(result);

    final data = result.data?['people'];
    final edges = data?['edges'] as List? ?? [];
    final pageInfo = data?['pageInfo'] as Map<String, dynamic>? ?? {};

    final contacts = edges
        .map((e) => Contact.fromTwenty(e['node'] as Map<String, dynamic>))
        .toList();

    return (
      contacts: contacts,
      endCursor: pageInfo['endCursor'] as String?,
      hasNextPage: pageInfo['hasNextPage'] as bool? ?? false,
    );
  }

  Future<Contact> getContactById(String id) async {
    final String query = getContactByIdQuery(_base.customFields['person']?.join('\n              ') ?? '');

    final QueryOptions options = QueryOptions(
      document: parseString(query),
      variables: {'id': id},
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final QueryResult result = await _base.queryWithRefresh(options);
    _base.handleResultException(result);

    final edges = result.data?['people']?['edges'] as List?;
    if (edges == null || edges.isEmpty) throw Exception('Contact not found');

    return Contact.fromTwenty(edges.first['node'] as Map<String, dynamic>);
  }

  Future<List<Contact>> getContactsByCompany(String companyId) async {
    final String query = getContactsByCompanyQuery(_base.customFields['person']?.join('\n              ') ?? '');

    final QueryOptions options = QueryOptions(
      document: parseString(query),
      variables: {
        'filter': {
          'companyId': {'eq': companyId},
        },
      },
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final QueryResult result = await _base.queryWithRefresh(options);
    _base.handleResultException(result);

    final edges = result.data?['people']?['edges'] as List?;
    if (edges == null) return [];

    return edges
        .map((e) => Contact.fromTwenty(e['node'] as Map<String, dynamic>))
        .toList();
  }

  Future<List<Contact>> getContactsByTask(String taskId) async {
    const String query = getContactsByTaskQuery;

    final QueryOptions options = QueryOptions(
      document: parseString(query),
      variables: {
        'filter': {
          'taskId': {'eq': taskId},
        },
      },
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final QueryResult result = await _base.queryWithRefresh(options);
    _base.handleResultException(result);

    final edges = result.data?['taskTargets']?['edges'] as List?;
    if (edges == null) return [];

    return edges
        .where((e) => e['node']?['targetPerson'] != null)
        .map(
          (e) => Contact.fromTwenty(
            e['node']['targetPerson'] as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  Future<Contact> createContact({
    required String firstName,
    required String lastName,
    String? email,
    String? phone,
  }) async {
    const String mutation = createContactMutation;

    final input = {
      'name': {'firstName': firstName, 'lastName': lastName},
      if (email != null) 'emails': {'primaryEmail': email},
      // Twenty works out the country from the calling code.
      if (phone != null) 'phones': {'primaryPhoneNumber': withCallingCode(phone)},
    };

    final MutationOptions options = MutationOptions(
      document: parseString(mutation),
      variables: {'input': input},
    );

    final QueryResult result = await _base.mutateWithRefresh(options);
    _base.handleResultException(result);

    return Contact.fromTwenty(
      result.data?['createPerson'] as Map<String, dynamic>,
    );
  }

  /// An empty [email] or [phone] removes it. The person's other addresses and
  /// numbers stay, and the first of them becomes the primary one.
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
    const String mutation = updateContactMutation;

    final input = <String, dynamic>{};
    if (firstName != null || lastName != null) {
      input['name'] = {
        'firstName': ?firstName,
        'lastName': ?lastName,
      };
    }
    // Twenty removes the other numbers when they are left out of an update.
    final additional = phone != null || email == ''
        ? await _additionalValues(id)
        : null;
    if (email == '') {
      final others = additional!.emails;
      input['emails'] = {
        'primaryEmail': others.firstOrNull ?? '',
        'additionalEmails': others.skip(1).toList(),
      };
    } else if (email != null) {
      input['emails'] = {'primaryEmail': email};
    }
    if (phone != null) {
      final others = additional!.phones;
      final first = phone.isEmpty ? others.firstOrNull : null;
      input['phones'] = {
        if (phone.isNotEmpty)
          'primaryPhoneNumber': withCallingCode(phone)
        else ...{
          'primaryPhoneNumber': first?['number'] ?? '',
          'primaryPhoneCallingCode': first?['callingCode'] ?? '',
          'primaryPhoneCountryCode': first?['countryCode'] ?? '',
          'primaryPhoneCategory': first?['category'] ?? '',
        },
        'additionalPhones': others.skip(first == null ? 0 : 1).toList(),
      };
    }
    if (clearCompany) {
      input['companyId'] = null;
    } else if (companyId != null) {
      input['companyId'] = companyId;
    }

    if (customFields != null && customFields.isNotEmpty) {
      input.addAll(customFields);
    }

    final MutationOptions options = MutationOptions(
      document: parseString(mutation),
      variables: {'id': id, 'input': input},
    );

    final QueryResult result = await _base.mutateWithRefresh(options);
    _base.handleResultException(result);

    return Contact.fromTwenty(
      result.data?['updatePerson'] as Map<String, dynamic>,
    );
  }

  Future<({List<String> emails, List<Map<String, dynamic>> phones})>
  _additionalValues(String id) async {
    final QueryResult result = await _base.queryWithRefresh(
      QueryOptions(
        document: parseString(getAdditionalValuesQuery),
        variables: {'id': id},
        fetchPolicy: FetchPolicy.networkOnly,
      ),
    );
    _base.handleResultException(result);
    final person = result.data?['person'];
    if (person == null) throw Exception('Contact not found');
    final emails = person['emails']?['additionalEmails'] as List?;
    final phones = person['phones']?['additionalPhones'] as List?;
    return (
      emails: [...?emails?.cast<String>()],
      phones: [...?phones?.cast<Map<String, dynamic>>()],
    );
  }

  Future<void> deleteContact(String id) async {
    const String mutation = deleteContactMutation;

    final MutationOptions options = MutationOptions(
      document: parseString(mutation),
      variables: {'id': id},
    );

    final QueryResult result = await _base.mutateWithRefresh(options);
    _base.handleResultException(result);
  }

  Future<List<Contact>> getRecentContacts({int limit = 5}) async {
    const String query = getRecentContactsQuery;

    final options = QueryOptions(
      document: parseString(query),
      variables: {'first': limit},
      fetchPolicy: FetchPolicy.networkOnly,
    );

    final result = await _base.queryWithRefresh(options);
    _base.handleResultException(result);

    final edges = result.data?['people']?['edges'] as List?;
    if (edges == null) return [];

    return edges
        .map((e) => Contact.fromTwenty(e['node'] as Map<String, dynamic>))
        .toList();
  }
}
