import Foundation

/// Shared observable progress and cancellation state for active file transfers.
final class TransferProgressState: ObservableObject {
    static let shared = TransferProgressState()

    @Published private(set) var isTransferring = false
    @Published private(set) var currentFileName = ""
    @Published private(set) var completedFiles = 0
    @Published private(set) var totalFiles = 0
    @Published private(set) var progress = 0.0

    private let lock = NSLock()
    private var cancelled = false

    private init() {}

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func beginBatch(totalFiles: Int) {
        lock.lock()
        cancelled = false
        lock.unlock()

        DispatchQueue.main.async {
            self.isTransferring = true
            self.totalFiles = totalFiles
            self.completedFiles = 0
            self.currentFileName = ""
            self.progress = 0.0
        }
    }

    func update(currentFileName: String, completedFiles: Int, totalFiles: Int, currentFileProgress: Double) {
        let clampedFile = min(max(currentFileProgress, 0.0), 1.0)
        let overall = totalFiles > 0
            ? min(max((Double(completedFiles) + clampedFile) / Double(totalFiles), 0.0), 1.0)
            : 0.0

        DispatchQueue.main.async {
            self.currentFileName = currentFileName
            self.completedFiles = completedFiles
            self.totalFiles = totalFiles
            self.progress = overall
        }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func finishBatch() {
        DispatchQueue.main.async {
            self.isTransferring = false
            self.currentFileName = ""
            self.completedFiles = 0
            self.totalFiles = 0
            self.progress = 0.0
        }
    }
}
