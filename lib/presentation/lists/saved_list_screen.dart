import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pocketcrm/core/di/navigation_prefs_provider.dart';
import 'package:pocketcrm/core/di/providers.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/core/localization/l10n_extension.dart';
import 'package:pocketcrm/domain/models/dynamic_record.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/presentation/lists/option_filter_bar.dart';
import 'package:pocketcrm/presentation/shared/edit_field.dart';
import 'package:pocketcrm/presentation/shared/empty_state_widget.dart';
import 'package:pocketcrm/presentation/shared/error_state_widget.dart';
import 'package:pocketcrm/presentation/shared/field_value_format.dart';
import 'package:pocketcrm/presentation/shared/skeleton_loading.dart';
import 'package:pocketcrm/presentation/shared/snackbar_helper.dart';
import 'package:pocketcrm/presentation/shared/twenty_ui.dart';
import 'package:pocketcrm/shared/widgets/constrained_content.dart';

/// The records of one list saved in Twenty, in the order and with the columns
/// set there.
class SavedListScreen extends ConsumerStatefulWidget {
  final String viewId;

  const SavedListScreen({super.key, required this.viewId});

  @override
  ConsumerState<SavedListScreen> createState() => _SavedListScreenState();
}

class _SavedListScreenState extends ConsumerState<SavedListScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;

  SavedListRecords get _records =>
      ref.read(savedListRecordsProvider(widget.viewId).notifier);

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      final position = _scrollController.position;
      if (position.pixels >= position.maxScrollExtent - 400) {
        _records.loadMore();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _open(DynamicRecord record) async {
    final path = switch (record.objectType) {
      'person' => '/contacts/${record.id}',
      'company' => '/companies/${record.id}',
      _ => '/objects/${record.objectType}/${record.id}',
    };
    await context.push(path);
    // An edit made on the record's page can change its place in the list.
    if (mounted) unawaited(_records.refresh());
  }

  /// Moves a record to another column of a board.
  Future<void> _move(DynamicRecord record, FieldMetadata field) => editField(
    context,
    entityId: record.id,
    entityType: record.objectType,
    field: field,
    value: record.data[field.name],
    onSave: (updated) async {
      if (record.objectType == 'person') {
        await ref
            .read(contactsProvider.notifier)
            .updateContact(record.id, customFields: updated);
      } else {
        await ref
            .read(companiesProvider.notifier)
            .updateCompany(record.id, customFields: updated);
      }
      if (mounted) await _records.refresh();
    },
  );

  Future<void> _togglePin(String pinId) async {
    HapticFeedback.lightImpact();
    final pinned = ref.read(navigationPrefsProvider).contains(pinId);
    final ok = await ref
        .read(navigationPrefsProvider.notifier)
        .togglePin(pinId);
    if (!ok && !pinned && mounted) {
      SnackbarHelper.showInfo(context, context.l10n.maxTabsReached);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final list = ref
        .watch(savedListsProvider)
        .valueOrNull
        ?.where((l) => l.id == widget.viewId)
        .firstOrNull;
    final pageAsync = ref.watch(savedListRecordsProvider(widget.viewId));
    final pinId = savedListNavId(widget.viewId);
    final isPinned = ref.watch(navigationPrefsProvider).contains(pinId);
    final hasFilters =
        list != null && filterableFields(list.object).isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Flexible(
              child: Text(
                list?.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (pageAsync.valueOrNull case final page?) ...[
              const SizedBox(width: 8),
              TwentyPillBadge(
                label: '${page.totalCount}',
                color: theme.colorScheme.primary,
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              size: 20,
            ),
            tooltip: l10n.pinnedTabs,
            onPressed: () => _togglePin(pinId),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(hasFilters ? 100 : 52),
          child: ConstrainedContent(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TwentySearchField(
                    controller: _searchController,
                    hintText: list == null ? '' : l10n.searchNamed(list.name),
                    onChanged: (query) {
                      _debounce?.cancel();
                      _debounce = Timer(
                        const Duration(milliseconds: 400),
                        () => _records.search(query),
                      );
                    },
                  ),
                ),
                if (hasFilters) OptionFilterBar(list: list),
              ],
            ),
          ),
        ),
      ),
      body: ConstrainedContent(
        child: pageAsync.when(
          data: (page) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(savedListsProvider);
              await _records.refresh();
            },
            child: page.records.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: SizedBox(
                        height: constraints.maxHeight,
                        child: EmptyStateWidget(
                          icon: Icons.format_list_bulleted,
                          title: list?.name ?? '',
                          message: l10n.noResultsMatchSearch,
                        ),
                      ),
                    ),
                  )
                : _buildRecords(context, list, page),
          ),
          loading: () => const ListSkeleton(),
          error: (err, _) => ErrorStateWidget(
            title: l10n.loadingError,
            message: err.toString().replaceAll('Exception: ', ''),
            onRetry: () {
              ref.invalidate(savedListsProvider);
              ref.invalidate(savedListRecordsProvider(widget.viewId));
            },
          ),
        ),
      ),
    );
  }

  Widget _buildRecords(
    BuildContext context,
    SavedList? list,
    SavedListPage page,
  ) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final isPerson = list?.object.nameSingular == 'person';
    final board = list?.boardField;
    final canMove =
        board != null &&
        canEditField(board) &&
        (isPerson || list?.object.nameSingular == 'company');
    return ListView.separated(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 32),
      itemCount: page.records.length + (page.hasNextPage ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        if (index == page.records.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final record = page.records[index];
        final summary = summarizeColumns(
          list?.columns ?? const [],
          record.data,
          locale: locale,
        );
        return Card(
          key: ValueKey(record.id),
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open(record),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  TwentyAvatar(
                    label: record.displayName,
                    size: 42,
                    isSquare: !isPerson,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.displayName,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (summary.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            summary,
                            style: theme.textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (canMove)
                    IconButton(
                      icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                      tooltip: board.label ?? board.name,
                      color: theme.colorScheme.primary,
                      onPressed: () => _move(record, board),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.45,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
