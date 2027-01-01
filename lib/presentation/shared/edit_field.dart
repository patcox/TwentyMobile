import 'package:flutter/material.dart';
import 'package:pocketcrm/core/localization/l10n_extension.dart';
import 'package:pocketcrm/domain/models/metadata/field_metadata.dart';
import 'package:pocketcrm/domain/models/metadata/field_option.dart';
import 'package:pocketcrm/presentation/shared/snackbar_helper.dart';
import 'package:pocketcrm/shared/widgets/custom_field_edit_dialog.dart';

/// Field types this app has an editor for. The rest hold objects or links that
/// a text box would overwrite with plain text.
const _editableTypes = {
  'TEXT',
  'NUMBER',
  'BOOLEAN',
  'DATE',
  'DATE_TIME',
  'SELECT',
  'MULTI_SELECT',
};

bool canEditField(FieldMetadata field) =>
    !field.isReadOnly && _editableTypes.contains(field.type.toUpperCase());

/// Lets the person change one field, with the editor that suits its type.
Future<void> editField(
  BuildContext context, {
  required String entityId,
  required String entityType,
  required FieldMetadata field,
  required Object? value,
  required Future<void> Function(Map<String, dynamic> customFields) onSave,
}) async {
  final Object? picked;
  switch (field.type.toUpperCase()) {
    case 'SELECT':
      final choice = await pickOption(context, field, value as String?);
      if (choice == null || choice.value == value) return;
      picked = choice.value;
    case 'MULTI_SELECT':
      final before = {...?(value as List?)?.whereType<String>()};
      final chosen = await pickOptionSet(context, field, before);
      if (chosen == null ||
          (chosen.length == before.length && chosen.containsAll(before))) {
        return;
      }
      picked = chosen.toList();
    default:
      return showDialog(
        context: context,
        builder: (context) => CustomFieldEditDialog(
          entityId: entityId,
          entityType: entityType,
          fieldName: field.name,
          initialValue: value,
          metadata: field,
          onSave: onSave,
        ),
      );
  }

  try {
    await onSave({field.name: picked});
  } catch (e) {
    if (context.mounted) {
      SnackbarHelper.showError(
        context,
        e.toString().replaceAll('Exception: ', ''),
      );
    }
  }
}

List<FieldOption> _activeOptions(FieldMetadata field) =>
    field.options.where((o) => o.isActive).toList()
      ..sort((a, b) => a.position.compareTo(b.position));

String _label(FieldOption option) =>
    option.label.isEmpty ? option.value : option.label;

/// One tap picks an option and closes the sheet. Null when it was dismissed;
/// a record holding null when the value was cleared.
Future<({String? value})?> pickOption(
  BuildContext context,
  FieldMetadata field,
  String? current,
) => _showSheet<({String? value})>(
  context,
  field,
  (context, _) => (
    actions: [
      if (current != null)
        TextButton(
          onPressed: () => Navigator.of(context).pop((value: null)),
          child: Text(context.l10n.clearValue),
        ),
    ],
    options: [
      for (final option in _activeOptions(field))
        ListTile(
          title: Text(_label(option)),
          selected: option.value == current,
          trailing: option.value == current ? const Icon(Icons.check) : null,
          onTap: () => Navigator.of(context).pop((value: option.value)),
        ),
    ],
  ),
);

/// Ticks any number of options. Null when the sheet was dismissed.
Future<Set<String>?> pickOptionSet(
  BuildContext context,
  FieldMetadata field,
  Set<String> current,
) {
  // Keeps values whose option was retired: Twenty leaves them on the record.
  var chosen = {...current};
  return _showSheet<Set<String>>(
    context,
    field,
    (context, setState) => (
      actions: [
        if (chosen.isNotEmpty)
          TextButton(
            onPressed: () => setState(() => chosen = {}),
            child: Text(context.l10n.clearValue),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(chosen),
          child: Text(context.l10n.done),
        ),
      ],
      options: [
        for (final option in _activeOptions(field))
          CheckboxListTile(
            value: chosen.contains(option.value),
            title: Text(_label(option)),
            onChanged: (on) => setState(() {
              on == true
                  ? chosen.add(option.value)
                  : chosen.remove(option.value);
            }),
          ),
      ],
    ),
  );
}

Future<T?> _showSheet<T>(
  BuildContext context,
  FieldMetadata field,
  ({List<Widget> actions, List<Widget> options}) Function(
    BuildContext context,
    StateSetter setState,
  )
  build,
) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => StatefulBuilder(
    builder: (context, setState) {
      final content = build(context, setState);
      return SafeArea(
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
                    ...content.actions,
                  ],
                ),
              ),
              ...content.options,
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    },
  ),
);
