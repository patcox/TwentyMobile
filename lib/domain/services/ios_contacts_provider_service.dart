import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const iosContactsProviderEnabledPrefKey = 'ios_contacts_provider_enabled';

/// Id of the Twenty list whose people show in iOS Contacts.
const iosContactsListPrefKey = 'ios_contacts_provider_list';

/// The person fields a snapshot needs, as a GraphQL selection. Birthday fields
/// are custom in Twenty, so only the ones in [fieldNames] are asked for.
String iosContactSelection(Iterable<String> fieldNames) {
  final known = fieldNames.toSet();
  return [
    'id',
    'name { firstName lastName }',
    'emails { primaryEmail additionalEmails }',
    'phones { primaryPhoneNumber primaryPhoneCallingCode additionalPhones }',
    'company { id name }',
    ..._birthdayParts.where(known.contains),
    ..._birthdayDates.where(known.contains),
  ].join('\n              ');
}

/// Separate numbers can hold a birthday with no year; a date can't.
const _birthdayParts = ['birthMonth', 'birthDay', 'birthYear'];
const _birthdayDates = ['birthday', 'birthDate', 'dateOfBirth'];

/// Converts a person as Twenty returns it into what the iOS side stores.
Map<String, Object> personToIosSnapshot(Map<String, dynamic> person) {
  String text(Object? value) => value is String ? value.trim() : '';
  List<String> unique(Iterable<String> values) =>
      {...values.where((v) => v.isNotEmpty)}.toList();
  String phone(Object? callingCode, Object? number) {
    final digits = text(number);
    if (digits.isEmpty || digits.startsWith('+')) return digits;
    return '${text(callingCode)}$digits';
  }

  final name = person['name'] as Map? ?? const {};
  final emails = person['emails'] as Map? ?? const {};
  final phones = person['phones'] as Map? ?? const {};
  final extraEmails = emails['additionalEmails'];
  final extraPhones = phones['additionalPhones'];

  final allEmails = unique([
    text(emails['primaryEmail']),
    if (extraEmails is List) ...extraEmails.map(text),
  ]);
  final allPhones = unique([
    phone(phones['primaryPhoneCallingCode'], phones['primaryPhoneNumber']),
    if (extraPhones is List)
      for (final extra in extraPhones.whereType<Map>())
        phone(extra['callingCode'], extra['number']),
  ]);
  final organization = text((person['company'] as Map?)?['name']);
  final birthday = _birthday(person);

  return {
    'id': person['id'] as String,
    'givenName': text(name['firstName']),
    'familyName': text(name['lastName']),
    if (allEmails.isNotEmpty) 'emails': allEmails,
    if (allPhones.isNotEmpty) 'phones': allPhones,
    if (organization.isNotEmpty) 'organization': organization,
    'birthday': ?birthday,
  };
}

Map<String, int>? _birthday(Map<String, dynamic> person) {
  final parts = [for (final key in _birthdayParts) person[key]];
  if (parts[0] is num && parts[1] is num) {
    return {
      'month': (parts[0] as num).toInt(),
      'day': (parts[1] as num).toInt(),
      if (parts[2] is num) 'year': (parts[2] as num).toInt(),
    };
  }
  for (final key in _birthdayDates) {
    final date = DateTime.tryParse('${person[key]}'.split('T').first);
    if (date != null) {
      return {'month': date.month, 'day': date.day, 'year': date.year};
    }
  }
  return null;
}

class IosContactsProviderService {
  IosContactsProviderService({MethodChannel? channel})
      : _channel = channel ??
            const MethodChannel('com.luciosoft.pocketcrm/ios_contacts_provider');

  static final IosContactsProviderService instance =
      IosContactsProviderService();

  final MethodChannel _channel;

  static bool get _isIos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> isSupported() async {
    if (!_isIos) return false;
    try {
      final supported = await _channel.invokeMethod<bool>('isSupported');
      return supported ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setEnabled(bool enabled) async {
    if (!_isIos) return false;
    final result = await _channel.invokeMethod<bool>(
      'setEnabled',
      {'enabled': enabled},
    );
    return result ?? false;
  }

  /// Replaces everyone in iOS Contacts' Twenty group with [people].
  Future<void> writeSnapshot(List<Map<String, Object>> people) async {
    if (!_isIos) return;
    await _channel.invokeMethod<void>('writeSnapshot', {'contacts': people});
  }

  Future<void> disableAndClear() async {
    if (!_isIos) return;
    try {
      await setEnabled(false);
    } catch (_) {}
    try {
      await writeSnapshot(const []);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(iosContactsProviderEnabledPrefKey, false);
      await prefs.remove(iosContactsListPrefKey);
    } catch (_) {}
  }
}
