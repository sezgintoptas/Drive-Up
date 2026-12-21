import Foundation

struct TransferRecord: Codable, Identifiable {
    var id: UUID = UUID()
    let fileName: String
    let sourcePath: String
    let destinationPath: String
    let isCopy: Bool
    let timestamp: Date
    var destinationFileName: String? = nil
    var isUndone: Bool? = nil

    private static let formatterLock = NSLock()
    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    var formattedDate: String {
        Self.formatterLock.lock()
        defer { Self.formatterLock.unlock() }
        return Self.displayFormatter.string(from: timestamp)
    }

    var actionDescription: String {
        if isUndone == true {
            return "Geri Alındı"
        }
        return isCopy ? "Kopyalandı" : "Taşındı"
    }

    var fullSourceURL: URL {
        URL(fileURLWithPath: sourcePath).appendingPathComponent(fileName)
    }

    var fullDestinationURL: URL {
        let targetName = destinationFileName ?? fileName
        return URL(fileURLWithPath: destinationPath).appendingPathComponent(targetName)
    }
}

final class TransferLogger {
    static let shared = TransferLogger()

    private let defaultsKey = "driveUpTransferLog"
    private let maxRecords = 100
    private let queue = DispatchQueue(label: "com.driveup.transferlogger")

    private init() {}

    func log(sourceURL: URL, destinationURL: URL, isCopy: Bool) {
        queue.async { [self] in
            var records = readRecordsLocked()
            let record = TransferRecord(
                fileName: sourceURL.lastPathComponent,
                sourcePath: sourceURL.deletingLastPathComponent().path,
                destinationPath: destinationURL.deletingLastPathComponent().path,
                isCopy: isCopy,
                timestamp: Date(),
                destinationFileName: destinationURL.lastPathComponent,
                isUndone: false
            )
            records.insert(record, at: 0)

            if records.count > maxRecords {
                records = Array(records.prefix(maxRecords))
            }

            writeRecordsLocked(records)
        }
    }

    func markUndone(id: UUID) {
        queue.sync {
            var records = readRecordsLocked()
            guard let index = records.firstIndex(where: { $0.id == id }) else { return }
            records[index].isUndone = true
            writeRecordsLocked(records)
        }
    }

    func loadRecords() -> [TransferRecord] {
        queue.sync {
            readRecordsLocked()
        }
    }

    func clearAll() {
        queue.sync {
            UserDefaults.standard.removeObject(forKey: defaultsKey)
        }
    }

    private func readRecordsLocked() -> [TransferRecord] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([TransferRecord].self, from: data) else {
            return []
        }
        return decoded
    }

    private func writeRecordsLocked(_ records: [TransferRecord]) {
        if let encoded = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(encoded, forKey: defaultsKey)
        }
    }
}
