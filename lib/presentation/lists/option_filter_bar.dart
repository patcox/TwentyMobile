import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/core/localization/l10n_extension.dart';
import 'package:pocketcrm/core/utils/color_utils.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';

/// A scrolling row of chips, one per field the list can be narrowed by.
class OptionFilterBar extends ConsumerWidget {
  final SavedList list;

  const OptionFilterBar({super.key, required this.list});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fields = filterableFields(list.object);
    if (fields.isEmpty) return const SizedBox.shrink();
    final selected = ref.watch(optionFiltersProvider(list.id));

    return ListChipRow(
      children: [
        for (final field in fields)
          _FilterChip(
            field: field,
            selected: selected[field.name] ?? const {},
            onPressed: () => pickOptions(context, ref, list, field),
          ),
      ],
    );
  }
}

/// The lists saved for an object, followed by the fields it can be narrowed
/// by. Choosing either opens the matching list.
class ObjectListsBar extends ConsumerWidget {
  final String objectName;

  const ObjectListsBar({super.key, required this.objectName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lists = ref.watch(savedListsForObjectProvider(objectName));
    final everything = ref.watch(indexListProvider(objectName));
    final fields = filterableFields(everything?.object);
    if (lists.isEmpty && fields.isEmpty) return const SizedBox.shrink();

    return ListChipRow(
      children: [
        for (final list in lists)
          ActionChip(
            avatar: Icon(
              ColorUtils.iconFromTwentyName(list.view.icon, outlined: true),
              size: 16,
            ),
            label: Text(list.name),
            visualDensity: VisualDensity.compact,
            onPressed: () => context.push('/lists/${list.id}'),
          ),
        if (everything != null)
          for (final field in fields)
            _FilterChip(
              field: field,
              selected: const {},
              onPressed: () async {
                ref.read(optionFiltersProvider(everything.id).notifier).state =
                    const {};
                final picked = await pickOptions(
                  context,
                  ref,
                  everything,
                  field,
                );
                if (picked && context.mounted) {
                  context.push('/lists/${everything.id}');
                }
              },
            ),
      ],
    );
  }
}

class ListChipRow extends StatelessWidget {
  final List<Widget> children;

  const ListChipRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, index) => Center(child: children[index]),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final FieldMetadata field;
  final Set<String> selected;
  final VoidCallback onPressed;

  const _FilterChip({
    required this.field,
    required this.selected,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final label = field.label ?? field.name;
    final names = [
      for (final option in field.options)
        if (selected.contains(option.value)) option.label,
    ];
    return FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            switch (names.length) {
              0 => label,
              1 => names.single,
              _ => '$label: ${names.length}',
            },
          ),
          const SizedBox(width: 2),
          const Icon(Icons.expand_more_rounded, size: 16),
        ],
      ),
      selected: selected.isNotEmpty,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      onSelected: (_) => onPressed(),
    );
  }
}

/// Lets the person tick options of [field] for [list]. True when something is
/// ticked once the sheet closes.
Future<bool> pickOptions(
  BuildContext context,
  WidgetRef ref,
  SavedList list,
  FieldMetadata field,
) async {
  final notifier = ref.read(optionFiltersProvider(list.id).notifier);
  final options = field.options.where((o) => o.isActive).toList()
    ..sort((a, b) => a.position.compareTo(b.position));
  var chosen = {...?notifier.state[field.name]};

  // Dragging the sheet away or tapping outside leaves the filter as it was.
  final applied = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        field.label ?? field.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (chosen.isNotEmpty)
                      TextButton(
                        onPressed: () => setSheetState(() => chosen = {}),
                        child: Text(context.l10n.clearFilters),
                      ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: Text(context.l10n.done),
                    ),
                  ],
                ),
              ),
              for (final option in options)
                CheckboxListTile(
                  value: chosen.contains(option.value),
                  title: Text(
                    option.label.isEmpty ? option.value : option.label,
                  ),
                  onChanged: (on) => setSheetState(() {
                    on == true
                        ? chosen.add(option.value)
                        : chosen.remove(option.value);
                  }),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    ),
  );
  if (applied != true) return false;

  notifier.state = {
    for (final entry in notifier.state.entries)
      if (entry.key != field.name) entry.key: entry.value,
    if (chosen.isNotEmpty) field.name: chosen,
  };
  return chosen.isNotEmpty;
}
