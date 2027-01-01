import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pocketcrm/core/di/saved_view_providers.dart';
import 'package:pocketcrm/core/utils/color_utils.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/presentation/shared/edit_field.dart';

/// A scrolling row of chips, one per field the list can be narrowed by. A board
/// starts with one per column, so switching column takes a single tap.
class OptionFilterBar extends ConsumerWidget {
  final SavedList list;

  const OptionFilterBar({super.key, required this.list});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fields = filterableFields(list.object);
    if (fields.isEmpty) return const SizedBox.shrink();
    final selected = ref.watch(optionFiltersProvider(list.id));
    final board = list.boardField;

    return ListChipRow(
      children: [
        if (board != null)
          for (final option in board.options.where((o) => o.isActive).toList()
            ..sort((a, b) => a.position.compareTo(b.position)))
            ChoiceChip(
              label: Text(option.label.isEmpty ? option.value : option.label),
              selected: selected[board.name]?.contains(option.value) ?? false,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: (on) =>
                  ref.read(optionFiltersProvider(list.id).notifier).state = {
                    for (final entry in selected.entries)
                      if (entry.key != board.name) entry.key: entry.value,
                    if (on) board.name: {option.value},
                  },
            ),
        for (final field in fields)
          if (field.id != board?.id)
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
  // Dragging the sheet away or tapping outside leaves the filter as it was.
  final chosen = await pickOptionSet(
    context,
    field,
    notifier.state[field.name] ?? const {},
  );
  if (chosen == null) return false;

  notifier.state = {
    for (final entry in notifier.state.entries)
      if (entry.key != field.name) entry.key: entry.value,
    if (chosen.isNotEmpty) field.name: chosen,
  };
  return chosen.isNotEmpty;
}
