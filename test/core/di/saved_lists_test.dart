import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/core/localization/object_names.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/domain/models/metadata/field_option.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/domain/models/saved_view.dart';
import 'package:pocketcrm/presentation/shared/field_value_format.dart';

Map<String, dynamic> viewJson({
  String id = 'v1',
  String type = 'TABLE',
  String object = 'o-person',
  Object? key,
  List<Map<String, dynamic>> fields = const [],
}) => {
  'id': id,
  'name': 'Birthdays',
  'objectMetadataId': object,
  'type': type,
  'key': key,
  'position': 1,
  'isActive': true,
  'viewFields': fields,
};

void main() {
  final circle = FieldMetadata(
    id: 'f-circle',
    name: 'circle',
    label: 'Circle',
    type: 'SELECT',
    options: const [
      FieldOption(value: 'CLOSE', label: 'Close friends'),
      FieldOption(value: 'OTHER', label: 'Other'),
    ],
  );
  final tags = FieldMetadata(
    id: 'f-tags',
    name: 'tags',
    label: 'Tags',
    type: 'MULTI_SELECT',
    options: const [FieldOption(value: 'CLUB', label: 'Club')],
  );
  final next = FieldMetadata(
    id: 'f-next',
    name: 'nextBirthday',
    label: 'Next birthday',
    type: 'DATE',
  );
  final age = FieldMetadata(
    id: 'f-age',
    name: 'turningAge',
    label: 'Turning',
    type: 'NUMBER',
  );
  final person = ObjectMetadata(
    id: 'o-person',
    nameSingular: 'person',
    namePlural: 'people',
    labelSingular: 'Person',
    labelPlural: 'People',
    fields: [circle, tags, next, age],
  );

  group('SavedView', () {
    test('orders visible columns and drops hidden and related ones', () {
      final view = SavedView.fromTwenty(
        viewJson(
          fields: [
            {'fieldMetadataId': 'b', 'isVisible': true, 'position': 2},
            {'fieldMetadataId': 'a', 'isVisible': true, 'position': 0.5},
            {'fieldMetadataId': 'c', 'isVisible': false, 'position': 1},
            {
              'fieldMetadataId': 'd',
              'isVisible': true,
              'position': 3,
              'relationTargetFieldMetadataId': 'x',
            },
          ],
        ),
      );
      expect(view!.fieldIds, ['a', 'b']);
    });

    test('ignores record pages and widgets', () {
      expect(SavedView.fromTwenty(viewJson(type: 'FIELDS_WIDGET')), isNull);
    });
  });

  group('resolveSavedLists', () {
    test('skips objects without a record page, and names the index list', () {
      final task = ObjectMetadata(
        id: 'o-task',
        nameSingular: 'task',
        namePlural: 'tasks',
      );
      final lists = resolveSavedLists(
        [
          SavedView.fromTwenty(viewJson(key: 'INDEX'))!,
          SavedView.fromTwenty(viewJson(id: 'v2', object: 'o-task'))!,
          SavedView.fromTwenty(viewJson(id: 'v3', object: 'gone'))!,
        ],
        [person, task],
      );
      expect(lists.map((l) => l.id), ['v1']);
      expect(lists.single.name, 'People');
    });
  });

  group('buildOptionFilter', () {
    test('matches any option within a field and every field at once', () {
      expect(
        buildOptionFilter(person, {
          'circle': {'CLOSE', 'OTHER'},
          'tags': {'CLUB'},
        }),
        {
          'and': [
            {
              'circle': {
                'in': ['CLOSE', 'OTHER'],
              },
            },
            {
              'tags': {
                'containsAny': ['CLUB'],
              },
            },
          ],
        },
      );
    });

    test('works on households too', () {
      final household = ObjectMetadata(
        id: 'o-company',
        nameSingular: 'company',
        namePlural: 'companies',
        fields: [tags],
      );
      expect(
        buildOptionFilter(household, {
          'tags': {'CLUB'},
        }),
        {
          'and': [
            {
              'tags': {
                'containsAny': ['CLUB'],
              },
            },
          ],
        },
      );
    });

    test('is null when nothing is ticked', () {
      expect(buildOptionFilter(person, {'circle': {}}), isNull);
    });
  });

  group('field values', () {
    final now = DateTime(2030, 6, 1, 23);
    setUpAll(() => initializeDateFormatting('en'));

    test('sums up a record in words', () {
      expect(
        summarizeColumns(
          [next, age, circle, tags],
          {
            'nextBirthday': '2030-06-02',
            'turningAge': 45.0,
            'circle': 'CLOSE',
            'tags': ['CLUB'],
          },
          locale: 'en',
          now: now,
        ),
        'Jun 2 · Turning 45 · Close friends · Club',
      );
    });

    test('leaves out who created a record and when', () {
      expect(
        summarizeColumns(
          [
            FieldMetadata(id: '1', name: 'createdBy', type: 'ACTOR'),
            FieldMetadata(id: '2', name: 'createdAt', type: 'DATE_TIME'),
            circle,
          ],
          {
            'createdBy': {'source': 'API', 'name': 'Import key'},
            'createdAt': '2030-01-01T00:00:00Z',
            'circle': 'CLOSE',
          },
        ),
        'Close friends',
      );
    });

    test('formats a phone field, and skips an empty one', () {
      final phones = FieldMetadata(id: 'p', name: 'phones', type: 'PHONES');
      expect(
        formatFieldValue(phones, {
          'primaryPhoneNumber': '6505550100',
          'primaryPhoneCallingCode': '+1',
        }),
        '(650) 555-0100',
      );
      expect(
        formatFieldValue(phones, {
          'primaryPhoneNumber': '',
          'primaryPhoneCallingCode': '+1',
        }),
        isNull,
      );
    });

    test('shows the year of a past date', () {
      expect(
        formatFieldValue(next, '2029-06-02', locale: 'en', now: now),
        'Jun 2, 2029',
      );
    });

    test('shows a code that has no option any more', () {
      expect(formatFieldValue(circle, 'GONE'), 'GONE');
    });
  });

  group('renamedObject', () {
    ObjectMetadata company(String singular, String plural) => ObjectMetadata(
      id: 'o-company',
      nameSingular: 'company',
      namePlural: 'companies',
      labelSingular: singular,
      labelPlural: plural,
    );

    test('uses the name given in Twenty', () {
      expect(renamedObject([company('Household', 'Households')], 'company'), (
        singular: 'Household',
        plural: 'Households',
      ));
    });

    test('is null for the standard name or a missing object', () {
      expect(renamedObject([company('Company', 'Companies')], 'company'), null);
      expect(renamedObject(const [], 'company'), null);
    });
  });
}
