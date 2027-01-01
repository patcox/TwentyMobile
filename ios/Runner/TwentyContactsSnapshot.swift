import Foundation

enum TwentyContactsSnapshot {
    static let appGroupId = "group.net.patcox.venti"
    static let fileName = "twenty_people.json"
    static let lastIdsKey = "twenty_people_last_ids"
    static let lastFingerprintsKey = "twenty_people_last_fingerprints"

    struct Person: Codable, Equatable, Sendable {
        struct Birthday: Codable, Equatable, Sendable {
            let month: Int
            let day: Int
            /// Missing when only the day is known.
            let year: Int?
        }

        let id: String
        let givenName: String
        let familyName: String
        let emails: [String]
        let phones: [String]
        let organization: String?
        let birthday: Birthday?

        init(
            id: String,
            givenName: String,
            familyName: String,
            emails: [String] = [],
            phones: [String] = [],
            organization: String? = nil,
            birthday: Birthday? = nil
        ) {
            self.id = id
            self.givenName = givenName
            self.familyName = familyName
            self.emails = emails
            self.phones = phones
            self.organization = organization
            self.birthday = birthday
        }

        /// Reads a person sent by the Dart side. Nil without an id.
        init?(map: [String: Any]) {
            guard let id = map["id"] as? String, !id.isEmpty else { return nil }
            var birthday: Birthday?
            if let raw = map["birthday"] as? [String: Any],
               let month = raw["month"] as? Int, (1...12).contains(month),
               let day = raw["day"] as? Int, (1...31).contains(day) {
                birthday = Birthday(month: month, day: day, year: raw["year"] as? Int)
            }
            self.init(
                id: id,
                givenName: map["givenName"] as? String ?? "",
                familyName: map["familyName"] as? String ?? "",
                emails: (map["emails"] as? [String] ?? []).compactMap(nonempty),
                phones: (map["phones"] as? [String] ?? []).compactMap(nonempty),
                organization: nonempty(map["organization"] as? String),
                birthday: birthday
            )
        }

        /// Stable field signature used to skip unchanged people in enumerateChanges.
        var fingerprint: String {
            let born = birthday.map { "\($0.month)-\($0.day)-\($0.year ?? 0)" } ?? ""
            return [
                id,
                givenName,
                familyName,
                emails.joined(separator: "\u{1f}"),
                phones.joined(separator: "\u{1f}"),
                organization ?? "",
                born,
            ].joined(separator: "\u{1e}")
        }
    }

    struct ChangeSet: Sendable {
        let updated: [Person]
        let deletedIds: [String]
    }

    struct Payload: Codable, Sendable {
        let generation: String
        let contacts: [Person]

        var generationData: Data {
            Data(generation.utf8)
        }

        var ids: [String] {
            contacts.map(\.id)
        }
    }

    static var directoryURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupId)?
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
    }

    static var fileURL: URL? {
        directoryURL?.appendingPathComponent(fileName)
    }

    static func load() -> Payload {
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode(Payload.self, from: data)
        else {
            return Payload(generation: "empty", contacts: [])
        }
        return payload
    }

    /// Replaces everyone. Returns false when nothing changed.
    @discardableResult
    static func write(contacts raw: [[String: Any]]) throws -> Bool {
        guard let directoryURL, let fileURL else {
            throw NSError(
                domain: "TwentyContactsSnapshot",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "App Group container is unavailable"]
            )
        }

        let contacts = raw.compactMap(Person.init(map:))
        let current = load()
        if current.generation != "empty", current.contacts == contacts { return false }

        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let payload = Payload(generation: UUID().uuidString, contacts: contacts)
        try JSONEncoder().encode(payload).write(to: fileURL, options: .atomic)
        return true
    }

    static func lastEnumeratedIds() -> [String] {
        let prints = lastEnumeratedFingerprints()
        if !prints.isEmpty {
            return Array(prints.keys)
        }
        return UserDefaults(suiteName: appGroupId)?.stringArray(forKey: lastIdsKey) ?? []
    }

    static func lastEnumeratedFingerprints() -> [String: String] {
        UserDefaults(suiteName: appGroupId)?.dictionary(forKey: lastFingerprintsKey) as? [String: String] ?? [:]
    }

    static func storeEnumeratedIds(_ ids: [String]) {
        UserDefaults(suiteName: appGroupId)?.set(ids, forKey: lastIdsKey)
    }

    static func storeEnumerated(_ contacts: [Person]) {
        let defaults = UserDefaults(suiteName: appGroupId)
        defaults?.set(contacts.map(\.id), forKey: lastIdsKey)
        var prints = [String: String](minimumCapacity: contacts.count)
        for person in contacts {
            prints[person.id] = person.fingerprint
        }
        defaults?.set(prints, forKey: lastFingerprintsKey)
    }

    /// Only people whose fields changed (or are new) plus IDs that disappeared.
    static func changes(from snapshot: Payload) -> ChangeSet {
        let previousPrints = lastEnumeratedFingerprints()
        let previousIds = previousPrints.isEmpty
            ? Set(lastEnumeratedIds())
            : Set(previousPrints.keys)
        let deletedIds = previousIds.subtracting(snapshot.ids)

        var updated: [Person] = []
        updated.reserveCapacity(min(snapshot.contacts.count, 64))
        for person in snapshot.contacts {
            if previousPrints[person.id] != person.fingerprint {
                updated.append(person)
            }
        }
        return ChangeSet(updated: updated, deletedIds: Array(deletedIds))
    }

    private static func nonempty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
