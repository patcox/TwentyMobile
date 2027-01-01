import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pocketcrm/core/di/metadata_provider.dart';
import 'package:pocketcrm/core/localization/l10n_extension.dart';
import 'package:pocketcrm/domain/models/metadata/object_metadata.dart';
import 'package:pocketcrm/l10n/app_localizations.dart';

/// The name a workspace gave one of Twenty's standard objects, such as
/// Companies renamed to Households. Null while it still has Twenty's own name,
/// so the app's translated wording applies.
({String singular, String plural})? renamedObject(
  List<ObjectMetadata> metadata,
  String nameSingular,
) {
  const standardLabels = {
    'person': ('Person', 'People'),
    'company': ('Company', 'Companies'),
    'opportunity': ('Opportunity', 'Opportunities'),
    'task': ('Task', 'Tasks'),
  };
  final object = metadata
      .where((o) => o.nameSingular == nameSingular)
      .firstOrNull;
  final singular = object?.labelSingular?.trim() ?? '';
  final plural = object?.labelPlural?.trim() ?? '';
  if (singular.isEmpty || plural.isEmpty) return null;
  if (standardLabels[nameSingular] == (singular, plural)) return null;
  return (singular: singular, plural: plural);
}

/// Every label about companies, in the workspace's own words when it renamed
/// the object.
class CompanyText {
  final AppLocalizations _l10n;
  final ({String singular, String plural})? _name;

  const CompanyText(this._l10n, this._name);

  /// For build methods: rebuilds when the workspace's names arrive.
  factory CompanyText.watch(BuildContext context, WidgetRef ref) =>
      CompanyText._from(
        context,
        ref.watch(workspaceMetadataProvider).valueOrNull,
      );

  /// For callbacks.
  factory CompanyText.read(BuildContext context, WidgetRef ref) =>
      CompanyText._from(
        context,
        ref.read(workspaceMetadataProvider).valueOrNull,
      );

  factory CompanyText._from(
    BuildContext context,
    List<ObjectMetadata>? metadata,
  ) => CompanyText(
    context.l10n,
    renamedObject(metadata ?? const [], 'company'),
  );

  String _pick(
    String standard,
    String Function(({String singular, String plural}) name) renamed,
  ) {
    final name = _name;
    return name == null ? standard : renamed(name);
  }

  String get singular => _pick(_l10n.company, (n) => n.singular);
  String get plural => _pick(_l10n.companies, (n) => n.plural);
  String get search =>
      _pick(_l10n.searchCompanies, (n) => _l10n.searchNamed(n.plural));
  String get add => _pick(_l10n.addCompany, (n) => _l10n.addNamed(n.singular));
  String get create =>
      _pick(_l10n.newCompany, (n) => _l10n.newNamed(n.singular));
  String get createFromPicker =>
      _pick(_l10n.createNewCompany, (n) => _l10n.newNamed(n.singular));
  String get edit =>
      _pick(_l10n.editCompany, (n) => _l10n.editNamed(n.singular));
  String get delete =>
      _pick(_l10n.deleteCompany, (n) => _l10n.deleteNamed(n.singular));
  String get select =>
      _pick(_l10n.selectCompany, (n) => _l10n.selectNamed(n.singular));
  String get save =>
      _pick(_l10n.saveCompany, (n) => _l10n.saveNamed(n.singular));
  String get nameLabel => _pick(_l10n.companyName, (_) => _l10n.nameLabel);
  String get details => _pick(_l10n.companyDetails, (n) => n.singular);
  String get created =>
      _pick(_l10n.companyCreated, (n) => _l10n.namedCreated(n.singular));
  String get updated =>
      _pick(_l10n.companyUpdated, (n) => _l10n.namedUpdated(n.singular));
  String get deleted =>
      _pick(_l10n.companyDeleted, (n) => _l10n.namedDeleted(n.singular));
  String get noneFound =>
      _pick(_l10n.noCompaniesFound, (n) => _l10n.noNamedFound(n.plural));
  String get noneInDatabase =>
      _pick(_l10n.noCompaniesInDatabase, (_) => _l10n.noResultsMatchSearch);
}
