import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pocketcrm/core/localization/l10n_extension.dart';
import 'package:pocketcrm/presentation/shared/snackbar_helper.dart';
import 'package:url_launcher/url_launcher.dart';

/// An address that opens in Maps, or is copied on a long press.
class AddressTile extends StatelessWidget {
  final String address;
  final String label;

  const AddressTile({super.key, required this.address, required this.label});

  /// Opens the Maps app on an iPhone and the browser elsewhere.
  static Uri mapsUri(String address) => Uri.https('maps.apple.com', '/', {
    'q': address.replaceAll('\n', ', '),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(
        Icons.location_on_outlined,
        size: 20,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(address, style: theme.textTheme.bodyLarge),
      subtitle: Text(label),
      trailing: Icon(
        Icons.north_east_rounded,
        size: 16,
        color: theme.colorScheme.primary,
      ),
      onTap: () =>
          launchUrl(mapsUri(address), mode: LaunchMode.externalApplication),
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: address));
        SnackbarHelper.showInfo(context, context.l10n.copiedToClipboard);
      },
    );
  }
}
