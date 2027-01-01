# TwentyContactsProvider

iOS 18+ Contact Provider extension. Twenty CRM people appear as a live **Twenty** container in the iOS Contacts app (not copied to iCloud).

## Already wired in this repo

- Target `TwentyContactsProvider` (`net.patcox.venti.contactsprovider`)
- Embedded in `Runner`
- App Group `group.net.patcox.venti` on Runner + this extension
- Snapshot file: App Group `Library/Application Support/twenty_people.json`
- Who is in it: the people on one list (saved view) chosen in Settings. The app fetches the whole list and replaces the snapshot when it opens or comes back to the front, and after a contact is edited. iOS is only told when something changed. Never write a partial list: everyone missing from it is removed from iOS Contacts.
- Each person carries their name, household or company, every phone and email, and a birthday (with or without a year).
- `enumerateChanges` sends only the field-level delta (fingerprint per person), not the whole directory.

If the Xcode project target is missing after a merge, recreate it:

1. Open `ios/Runner.xcworkspace` in Xcode 16+.
2. File → New → Target → **Contact Provider Extension**.
3. Product Name: `TwentyContactsProvider`.
4. Bundle ID: `net.patcox.venti.contactsprovider`.
5. Language: Swift. Deployment target: **iOS 18.0**.
6. Replace generated sources with the files in this folder and `ios/Runner/TwentyContactsSnapshot.swift` (add that file to this target’s Compile Sources).
7. Signing & Capabilities → App Groups → `group.net.patcox.venti` (same on Runner).
8. Confirm Runner **Embed Foundation Extensions** includes `TwentyContactsProvider.appex`.
9. Extension point (Info.plist):
   - ExtensionKit: `com.apple.contact.provider.extension`
   - Legacy NSExtension: `com.apple.contactprovider`

Enable the App Group for the App ID in the Apple Developer portal, then regenerate provisioning profiles.
