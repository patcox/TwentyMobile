import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pocketcrm/core/di/dynamic_object_provider.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/domain/services/ios_contacts_provider_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ContactsSyncState {
  final bool enabled;
  final String? listId;
  final bool isSyncing;

  /// Result of the last sync since the app started.
  final int? syncedCount;
  final Object? error;

  const ContactsSyncState({
    this.enabled = false,
    this.listId,
    this.isSyncing = false,
    this.syncedCount,
    this.error,
  });
}

/// Keeps the Twenty group in iOS Contacts equal to the people on one list.
class ContactsSync extends Notifier<ContactsSyncState> {
  Timer? _debounce;

  /// Only the newest sync may write, so switching lists while one is running
  /// can't leave the old list's people behind.
  int _generation = 0;

  IosContactsProviderService get _service =>
      ref.read(iosContactsServiceProvider);

  @override
  ContactsSyncState build() {
    ref.onDispose(() => _debounce?.cancel());
    return const ContactsSyncState();
  }

  /// Reads the saved choice, then syncs if it is on.
  Future<void> loadAndSync() async {
    final prefs = await SharedPreferences.getInstance();
    final listId = prefs.getString(iosContactsListPrefKey);
    state = ContactsSyncState(
      enabled:
          listId != null &&
          (prefs.getBool(iosContactsProviderEnabledPrefKey) ?? false),
      listId: listId,
      syncedCount: state.syncedCount,
    );
    if (state.enabled) await _sync(listId!);
  }

  /// Shows the people on [listId] in iOS Contacts from now on.
  Future<void> enable(String listId) async {
    final wasEnabled = state.enabled;
    if (!await _sync(listId)) return;
    if (!wasEnabled) {
      try {
        if (!await _service.setEnabled(true)) {
          throw Exception('iOS did not allow it');
        }
      } catch (e) {
        state = ContactsSyncState(listId: listId, error: e);
        return;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(iosContactsListPrefKey, listId);
    await prefs.setBool(iosContactsProviderEnabledPrefKey, true);
    state = ContactsSyncState(
      enabled: true,
      listId: listId,
      syncedCount: state.syncedCount,
    );
  }

  Future<void> disable() async {
    stop();
    await _service.disableAndClear();
  }

  /// Drops any sync in progress, so none can write after a logout. The saved
  /// choice stays; [loadAndSync] picks it up again.
  void stop() {
    _generation++;
    _debounce?.cancel();
    state = const ContactsSyncState();
  }

  /// Syncs shortly after an edit; several edits in a row count as one.
  void syncSoon() {
    if (!state.enabled) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      if (state.enabled) unawaited(_sync(state.listId!));
    });
  }

  /// Returns whether the whole list was written. On any failure iOS Contacts
  /// keeps the people it already has.
  Future<bool> _sync(String listId) async {
    final generation = ++_generation;
    final before = state;
    state = ContactsSyncState(
      enabled: before.enabled,
      listId: before.listId,
      isSyncing: true,
      syncedCount: before.syncedCount,
    );
    try {
      final lists = await ref.refresh(savedListsProvider.future);
      final list = lists.where((l) => l.id == listId).firstOrNull;
      if (list == null || list.object.nameSingular != 'person') {
        throw Exception('The list no longer exists in Twenty');
      }
      final connector = await ref.read(dynamicObjectConnectorProvider.future);
      final people = await connector.getAllViewNodes(
        list.object,
        viewId: listId,
        selection: iosContactSelection(
          list.object.fields.where((f) => f.isActive).map((f) => f.name),
        ),
      );
      if (generation != _generation) return false;
      await _service.writeSnapshot(people.map(personToIosSnapshot).toList());
      if (generation != _generation) return false;
      state = ContactsSyncState(
        enabled: before.enabled,
        listId: before.listId,
        syncedCount: people.length,
      );
      return true;
    } catch (e) {
      debugPrint('iOS contacts sync failed: $e');
      if (generation == _generation) {
        state = ContactsSyncState(
          enabled: before.enabled,
          listId: before.listId,
          syncedCount: before.syncedCount,
          error: e,
        );
      }
      return false;
    }
  }
}

final iosContactsServiceProvider = Provider<IosContactsProviderService>(
  (ref) => IosContactsProviderService.instance,
);

final contactsSyncProvider = NotifierProvider<ContactsSync, ContactsSyncState>(
  ContactsSync.new,
);
