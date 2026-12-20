import Foundation

enum WidgetSharedStorage {
    static let appGroupIdentifier = "group.com.sergeyluzhinpersonalteam.FinancePOC"

    static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }
}

struct WidgetSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var label: String
    var balanceMinor: Int
    var updatedAt: Date
    var changeNumber: Int

    init(
        version: Int = currentVersion,
        label: String,
        balanceMinor: Int,
        updatedAt: Date,
        changeNumber: Int
    ) {
        self.version = version
        self.label = label
        self.balanceMinor = balanceMinor
        self.updatedAt = updatedAt
        self.changeNumber = changeNumber
    }
}

enum WidgetSnapshotLoadResult {
    case containerUnavailable
    case empty
    case snapshot(WidgetSnapshot)
    case failedRead(any Error)
}

enum WidgetSnapshotStoreError: Error {
    case missingContainer
    case invalidData
    case unknownVersion(Int)
}

final class WidgetSnapshotStore {
    private let containerURL: URL?
    private let fileName: String

    init(containerURL: URL?, fileName: String = "widget-snapshot.json") {
        self.containerURL = containerURL
        self.fileName = fileName
    }

    func loadSnapshot() -> WidgetSnapshotLoadResult {
        guard let containerURL else {
            return .containerUnavailable
        }
        let fileURL = containerURL.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .empty
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            return .failedRead(error)
        }
        guard !data.isEmpty else {
            return .failedRead(WidgetSnapshotStoreError.invalidData)
        }
        do {
            let snapshot = try Self.decoder.decode(WidgetSnapshot.self, from: data)
            guard snapshot.version == WidgetSnapshot.currentVersion else {
                return .failedRead(WidgetSnapshotStoreError.unknownVersion(snapshot.version))
            }
            return .snapshot(snapshot)
        } catch {
            return .failedRead(error)
        }
    }

    func saveSnapshot(_ snapshot: WidgetSnapshot) throws {
        try writeData(try Self.encoder.encode(snapshot))
    }

    func writeCorruptedSnapshot() throws {
        try writeData(Data("not json".utf8))
    }

    func deleteSnapshot() throws {
        guard let containerURL else {
            throw WidgetSnapshotStoreError.missingContainer
        }
        let fileURL = containerURL.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: fileURL)
    }

    @discardableResult
    func writeCurrentState(balanceMinor: Int) throws -> WidgetSnapshot {
        var previousChangeNumber = 0
        if case let .snapshot(previous) = loadSnapshot() {
            previousChangeNumber = previous.changeNumber
        }
        let snapshot = WidgetSnapshot(
            label: String(UUID().uuidString.prefix(8)),
            balanceMinor: balanceMinor,
            updatedAt: Date(),
            changeNumber: previousChangeNumber + 1
        )
        try saveSnapshot(snapshot)
        return snapshot
    }

    private func writeData(_ data: Data) throws {
        guard let containerURL else {
            throw WidgetSnapshotStoreError.missingContainer
        }
        try FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
        let fileURL = containerURL.appendingPathComponent(fileName)
        let temporaryURL = containerURL.appendingPathComponent("\(fileName).tmp-\(UUID().uuidString)")
        try data.write(to: temporaryURL, options: .atomic)
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: temporaryURL)
            } else {
                try FileManager.default.moveItem(at: temporaryURL, to: fileURL)
            }
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}