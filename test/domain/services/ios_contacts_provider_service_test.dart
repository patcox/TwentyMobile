import 'package:flutter_test/flutter_test.dart';
import 'package:pocketcrm/domain/services/ios_contacts_provider_service.dart';

void main() {
  group('personToIosSnapshot', () {
    test('keeps every phone and email, the household and the birthday', () {
      expect(
        personToIosSnapshot({
          'id': 'p1',
          'name': {'firstName': 'Ada', 'lastName': 'Example'},
          'emails': {
            'primaryEmail': 'ada@example.com',
            'additionalEmails': ['ada@work.example', 'ada@example.com', ''],
          },
          'phones': {
            'primaryPhoneNumber': '5550100',
            'primaryPhoneCallingCode': '+1',
            'additionalPhones': [
              {'callingCode': '+44', 'countryCode': 'GB', 'number': '5550101'},
              {'callingCode': '+1', 'countryCode': 'US', 'number': '5550100'},
            ],
          },
          'company': {'id': 'c1', 'name': 'The Examples'},
          'birthMonth': 2,
          'birthDay': 29,
          'birthYear': 1980,
        }),
        {
          'id': 'p1',
          'givenName': 'Ada',
          'familyName': 'Example',
          'emails': ['ada@example.com', 'ada@work.example'],
          'phones': ['+15550100', '+445550101'],
          'organization': 'The Examples',
          'birthday': {'month': 2, 'day': 29, 'year': 1980},
        },
      );
    });

    test('leaves out whatever is empty', () {
      expect(
        personToIosSnapshot({
          'id': 'p2',
          'name': {'firstName': ' Bo ', 'lastName': ''},
          'emails': {'primaryEmail': '', 'additionalEmails': null},
          'phones': {
            'primaryPhoneNumber': '',
            'primaryPhoneCallingCode': '+1',
            'additionalPhones': null,
          },
          'company': null,
        }),
        {'id': 'p2', 'givenName': 'Bo', 'familyName': ''},
      );
    });

    test('keeps a birthday without a year', () {
      expect(
        personToIosSnapshot({
          'id': 'p3',
          'birthMonth': 7,
          'birthDay': 4,
          'birthYear': null,
        })['birthday'],
        {'month': 7, 'day': 4},
      );
    });

    test('reads a birthday held in a date field, whatever the time zone', () {
      expect(
        personToIosSnapshot({
          'id': 'p4',
          'birthMonth': null,
          'birthDate': '1990-03-01',
        })['birthday'],
        {'month': 3, 'day': 1, 'year': 1990},
      );
    });

    test('does not double a calling code', () {
      expect(
        personToIosSnapshot({
          'id': 'p5',
          'phones': {
            'primaryPhoneNumber': '+15550100',
            'primaryPhoneCallingCode': '+1',
          },
        })['phones'],
        ['+15550100'],
      );
    });
  });

  test('asks only for birthday fields the workspace has', () {
    final selection = iosContactSelection(['name', 'birthMonth']);
    expect(selection, contains('birthMonth'));
    expect(selection, isNot(contains('birthDate')));
    expect(selection, isNot(contains('birthYear')));
  });
}
