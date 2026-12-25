import AppKit
import SwiftUI

struct TransferHistoryView: View {
    @State private var records: [TransferRecord] = TransferLogger.shared.loadRecords()
    @State private var searchText = ""
    @State private var showClearConfirm = false
    @State private var errorMessage: String?
    @State private var historyObserver: NSObjectProtocol?

    private var filteredRecords: [TransferRecord] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Array(records.prefix(50)) }

        return records.filter { record in
            record.fileName.localizedCaseInsensitiveContains(trimmed)
                || (record.destinationFileName?.localizedCaseInsensitiveContains(trimmed) ?? false)
                || record.destinationPath.localizedCaseInsensitiveContains(trimmed)
                || record.actionDescription.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        Form {
            Section {
                if filteredRecords.isEmpty {
                    ContentUnavailableView {
                        Label(searchText.isEmpty ? "Geçmiş Boş" : "Sonuç Yok", systemImage: searchText.isEmpty ? "clock" : "magnifyingglass")
                    } description: {
                        Text(searchText.isEmpty ? "Henüz kayıtlı bir transfer işlemi yok." : "\"\(searchText)\" için eşleşen kayıt bulunamadı.")
                    }
                    .frame(height: 120)
                } else {
                    ForEach(filteredRecords) { record in
                        historyRow(for: record)
                    }
                }
            } header: {
                HStack {
                    Text("Son Transferler")
                    Spacer()
                    if !records.isEmpty {
                        Button(role: .destructive) {
                            showClearConfirm = true
                        } label: {
                            Label("Temizle", systemImage: "trash")
                                .font(.caption)
                        }
                    }
                }
            } footer: {
                if !filteredRecords.isEmpty {
                    Text("\(filteredRecords.count) transfer kaydı gösteriliyor.")
                }
            }
        }
        .formStyle(.grouped)
        .searchable(text: $searchText, prompt: "Dosya adı veya klasör ara…")
        .confirmationDialog("Geçmişi Temizle", isPresented: $showClearConfirm) {
            Button("Tüm Geçmişi Sil", role: .destructive) {
                TransferLogger.shared.clearAll()
                withAnimation { records = [] }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Tüm transfer geçmişi silinecek. Bu işlem geri alınamaz.")
        }
        .errorAlert(title: "İşlem Başarısız", message: $errorMessage)
        .onAppear {
            records = TransferLogger.shared.loadRecords()
            if historyObserver == nil {
                historyObserver = NotificationCenter.default.addObserver(
                    forName: .transferHistoryDidChange,
                    object: nil,
                    queue: .main
                ) { _ in
                    records = TransferLogger.shared.loadRecords()
                }
            }
        }
        .onDisappear {
            if let observer = historyObserver {
                NotificationCenter.default.removeObserver(observer)
                historyObserver = nil
            }
        }
    }

    private func historyRow(for record: TransferRecord) -> some View {
        let isUndone = record.isUndone == true
        let tint: Color = isUndone ? .secondary : (record.isCopy ? .blue : .orange)
        let icon = isUndone ? "arrow.uturn.backward.circle" : (record.isCopy ? "doc.on.doc" : "arrow.right.doc.on.clipboard")

        return HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .font(.body)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(record.destinationFileName ?? record.fileName)
                    .font(.body)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(record.actionDescription)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.12)))
                    Text("→ \(record.destinationPath)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            Text(record.formattedDate)
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Button { showInFinder(record) } label: {
                Image(systemName: "magnifyingglass").font(.caption)
            }
            .buttonStyle(.borderless)
            .help("Finder'da Göster")

            Button { undoRecord(record) } label: {
                Image(systemName: "arrow.uturn.backward").font(.caption)
            }
            .buttonStyle(.borderless)
            .disabled(isUndone)
            .help(isUndone ? "Zaten geri alındı" : "Geri Al")
        }
        .padding(.vertical, 2)
    }

    private func showInFinder(_ record: TransferRecord) {
        let targetURL = record.isUndone == true ? record.fullSourceURL : record.fullDestinationURL
        guard FileManager.default.fileExists(atPath: targetURL.path) else {
            errorMessage = "\"\(targetURL.lastPathComponent)\" artık bu konumda bulunamıyor."
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([targetURL])
    }

    private func undoRecord(_ record: TransferRecord) {
        let result = NotificationManager.shared.undoTransfer(
            sourceURL: record.fullSourceURL,
            destinationURL: record.fullDestinationURL,
            isCopy: record.isCopy,
            sendResultNotification: false
        )

        switch result {
        case .success:
            TransferLogger.shared.markUndone(id: record.id)
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }
}
