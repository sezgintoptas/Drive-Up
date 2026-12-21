import Foundation

struct TransferRecord: Codable, Identifiable {
    var id: UUID = UUID()
    let fileName: String
    let sourcePath: String
    let destinationPath: String
    let isCopy: Bool
    let timestamp: Date

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }

    var actionDescription: String {
        isCopy ? "Kopyalandı" : "Taşındı"
    }
}

class TransferLogger {
    static let shared = TransferLogger()
    private let defaultsKey = "driveUpTransferLog"
    private let maxRecords = 100

    private init() {}

    func log(sourceURL: URL, destinationURL: URL, isCopy: Bool) {
        var records = loadRecords()
        let record = TransferRecord(
            fileName: sourceURL.lastPathComponent,
            sourcePath: sourceURL.deletingLastPathComponent().path,
            destinationPath: destinationURL.deletingLastPathComponent().path,
            isCopy: isCopy,
            timestamp: Date()
        )
        records.insert(record, at: 0)

        // Maksimum kayıt sayısını aşmayı önle
        if records.count > maxRecords {
            records = Array(records.prefix(maxRecords))
        }

        save(records)
    }

    func loadRecords() -> [TransferRecord] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([TransferRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    func clearAll() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    private func save(_ records: [TransferRecord]) {
        if let encoded = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(encoded, forKey: defaultsKey)
        }
    }
}
