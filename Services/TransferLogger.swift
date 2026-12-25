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
        if isUndone == true { return "Geri Alındı" }
        return isCopy ? "Kopyalandı" : "Taşındı"
    }

    var fullSourceURL: URL {
        URL(fileURLWithPath: sourcePath).appendingPathComponent(fileName)
    }

    var fullDestinationURL: URL {
        URL(fileURLWithPath: destinationPath).appendingPathComponent(destinationFileName ?? fileName)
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
            notifyDidChange()
        }
    }

    func markUndone(id: UUID) {
        queue.sync {
            var records = readRecordsLocked()
            guard let index = records.firstIndex(where: { $0.id == id }) else { return }
            records[index].isUndone = true
            writeRecordsLocked(records)
            notifyDidChange()
        }
    }

    func markUndone(sourcePath: String, destinationPath: String) {
        queue.sync {
            var records = readRecordsLocked()
            guard let index = records.firstIndex(where: {
                $0.isUndone != true
                    && $0.fullSourceURL.path == sourcePath
                    && $0.fullDestinationURL.path == destinationPath
            }) else { return }
            records[index].isUndone = true
            writeRecordsLocked(records)
            notifyDidChange()
        }
    }

    func loadRecords() -> [TransferRecord] {
        queue.sync { readRecordsLocked() }
    }

    func clearAll() {
        queue.sync {
            UserDefaults.standard.removeObject(forKey: defaultsKey)
            notifyDidChange()
        }
    }

    private func notifyDidChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .transferHistoryDidChange, object: nil)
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
        guard let encoded = try? JSONEncoder().encode(records) else { return }
        UserDefaults.standard.set(encoded, forKey: defaultsKey)
    }
}

extension Notification.Name {
    static let transferHistoryDidChange = Notification.Name("driveUp.transferHistoryDidChange")
}
