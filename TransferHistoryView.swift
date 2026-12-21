import SwiftUI

@available(macOS 14.0, *)
struct TransferHistoryView: View {
    @State private var records: [TransferRecord] = TransferLogger.shared.loadRecords()
    @State private var showClearConfirm = false

    var body: some View {
        Form {
            Section {
                if records.isEmpty {
                    ContentUnavailableView {
                        Label("Geçmiş Boş", systemImage: "clock")
                    } description: {
                        Text("Henüz kayıtlı bir transfer işlemi yok.")
                    }
                    .frame(height: 120)
                } else {
                    ForEach(records.prefix(50)) { record in
                        HStack(spacing: 10) {
                            Image(systemName: record.isCopy ? "doc.on.doc" : "arrow.right.doc.on.clipboard")
                                .foregroundStyle(record.isCopy ? .blue : .orange)
                                .font(.body)
                                .frame(width: 24)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.fileName)
                                    .font(.body)
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(record.actionDescription)
                                        .font(.caption)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(record.isCopy ? Color.blue.opacity(0.12) : Color.orange.opacity(0.12))
                                        )
                                    Text("→ \(record.destinationPath)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }

                            Spacer()

                            Text(record.formattedDate)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 2)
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
                if !records.isEmpty {
                    Text("En son \(min(records.count, 50)) transfer kaydı gösteriliyor.")
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Geçmişi Temizle", isPresented: $showClearConfirm) {
            Button("Tüm Geçmişi Sil", role: .destructive) {
                TransferLogger.shared.clearAll()
                withAnimation { records = [] }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Tüm transfer geçmişi silinecek. Bu işlem geri alınamaz.")
        }
        .onAppear {
            records = TransferLogger.shared.loadRecords()
        }
    }
}
