import SwiftUI
import ServiceManagement
import Carbon

// MARK: - Settings Tab Enum

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "Genel"
    case folders = "Hedef Klasörler"
    case permissions = "İzinler"
    case history = "Transfer Geçmişi"
    case about = "Hakkında"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general:     return "gearshape"
        case .folders:     return "folder"
        case .permissions: return "lock.shield"
        case .history:     return "clock.arrow.circlepath"
        case .about:       return "info.circle"
        }
    }
}

// MARK: - Main Settings View

@available(macOS 14.0, *)
struct SettingsView: View {
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 220)
        } detail: {
            detailView(for: selectedTab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(width: 650, height: 450)
    }

    @ViewBuilder
    private func detailView(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            GeneralSettingsView()
        case .folders:
            FoldersSettingsView()
        case .permissions:
            PermissionsSettingsView()
        case .history:
            TransferHistoryView()
        case .about:
            AboutSettingsView()
        }
    }
}

// MARK: - Genel Ayarlar

@available(macOS 14.0, *)
private struct GeneralSettingsView: View {
    @State private var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Giriş Yaparken Aç")
                        Text("macOS'e giriş yaptığınızda Drive Up otomatik başlar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: launchAtLogin) { _, newValue in
                    do {
                        if newValue {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                    } catch {
                        errorMessage = "Başlangıç ayarı değiştirilemedi: \(error.localizedDescription)"
                        launchAtLogin = !newValue
                    }
                }
            } header: {
                Text("Başlangıç")
            }
        }
        .formStyle(.grouped)
        .alert("Hata", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { errorMessage = nil }
        } message: {
            if let msg = errorMessage { Text(msg) }
        }
    }
}

// MARK: - Hedef Klasörler

@available(macOS 14.0, *)
private struct ZoneRowView: View {
    let zone: DropZone
    let index: Int
    let isExpanded: Bool
    let onTap: () -> Void
    let onDelete: () -> Void

    private var effectiveBinding: ShortcutBinding? {
        zone.shortcutBinding
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: isExpanded ? "folder.fill.badge.gearshape" : "folder.fill")
                    .foregroundStyle(isExpanded ? Color.accentColor : .secondary)
                    .font(.title3)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(zone.name)
                        .font(.body.weight(isExpanded ? .medium : .regular))
                    Text(zone.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                if let binding = effectiveBinding, binding.isEnabled {
                    Text(binding.displayLabel)
                        .font(.caption.monospaced())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.accentColor.opacity(0.12))
                        )
                        .foregroundStyle(Color.accentColor)
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.body)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("\(zone.name) hedef klasörünü kaldır")
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
        }
    }
}

// MARK: - Kısayol Kaydedici

@available(macOS 14.0, *)
private struct ShortcutRecorderView: View {
    let zone: DropZone
    let index: Int
    @ObservedObject var manager: DropZoneManager

    @State private var isRecording = false
    @State private var conflictMessage: String?
    @State private var showConflictAlert = false
    @State private var pendingBinding: ShortcutBinding?

    private var effectiveBinding: ShortcutBinding? {
        zone.shortcutBinding
    }

    private var isCustom: Bool {
        zone.shortcutBinding != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Kısayol") {
                HStack(spacing: 8) {
                    shortcutDisplay
                    actionButtons
                }
            }

            if isRecording {
                recordingIndicator
            }
        }
        .alert("Kısayol Çakışması", isPresented: $showConflictAlert) {
            Button("Yine de Ata") {
                if let binding = pendingBinding {
                    manager.updateShortcut(id: zone.id, binding: binding)
                    pendingBinding = nil
                }
            }
            Button("İptal", role: .cancel) {
                pendingBinding = nil
            }
        } message: {
            Text(conflictMessage ?? "")
        }
    }

    @ViewBuilder
    private var shortcutDisplay: some View {
        if isRecording {
            Text("Tuşlara basın…")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(Color.accentColor, lineWidth: 1.5)
                )
                .onAppear { startListening() }
        } else if let binding = effectiveBinding, binding.isEnabled {
            Text(binding.displayLabel)
                .font(.callout.monospaced())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.accentColor.opacity(0.12))
                )
                .foregroundStyle(Color.accentColor)
        } else {
            Text("Yok")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if isRecording {
            Button("İptal") {
                isRecording = false
            }
            .controlSize(.small)
        } else {
            Button("Değiştir") {
                isRecording = true
            }
            .controlSize(.small)

            if isCustom {
                Button("Kaldır") {
                    manager.updateShortcut(id: zone.id, binding: nil)
                }
                .controlSize(.small)
                .foregroundStyle(.red)
            }
        }
    }

    private var recordingIndicator: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(.red)
                .frame(width: 6, height: 6)
            Text("Kayıt modu — modifier + tuş kombinasyonu basın")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func startListening() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [self] event in
            guard isRecording else { return event }

            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])

            // Escape → iptal
            if event.keyCode == UInt16(kVK_Escape) {
                DispatchQueue.main.async { isRecording = false }
                return nil
            }

            let newBinding = ShortcutBinding(
                keyCode: event.keyCode,
                modifierFlags: flags.rawValue
            )

            let conflict = ConflictChecker.check(
                keyCode: event.keyCode,
                modifiers: flags.rawValue,
                excludingZoneID: zone.id
            )

            DispatchQueue.main.async {
                isRecording = false

                switch conflict {
                case .noModifier:
                    conflictMessage = "En az bir modifier tuşu (⌃, ⌥, ⌘, ⇧) gerekli."
                    showConflictAlert = true

                case .systemBlocked(let reason):
                    conflictMessage = "Bu kısayol macOS sistemi tarafından kullanılıyor:\n\(reason)\n\nBu kısayol atanamaz."
                    showConflictAlert = true

                case .inAppDuplicate(let zoneName):
                    conflictMessage = "Bu kısayol zaten \"\(zoneName)\" klasörüne atanmış.\nDeğiştirmek ister misiniz?"
                    pendingBinding = newBinding
                    showConflictAlert = true

                case .potentialConflict(let warning):
                    conflictMessage = "Uyarı: \(warning)\n\nYine de atamak ister misiniz?"
                    pendingBinding = newBinding
                    showConflictAlert = true

                case .none:
                    manager.updateShortcut(id: zone.id, binding: newBinding)
                }
            }

            return nil
        }
    }
}

// MARK: - Zone Detay Paneli

@available(macOS 14.0, *)
private struct ZoneDetailView: View {
    let zone: DropZone
    let index: Int
    @ObservedObject var manager: DropZoneManager
    @State private var editedName: String
    @State private var errorMessage: String?

    init(zone: DropZone, index: Int, manager: DropZoneManager) {
        self.zone = zone
        self.index = index
        self.manager = manager
        _editedName = State(initialValue: zone.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()

            nameField
            folderField
            ShortcutRecorderView(zone: zone, index: index, manager: manager)
            actionButtons
        }
        .padding(.leading, 34)
        .padding(.vertical, 6)
        .alert("Hata", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { errorMessage = nil }
        } message: {
            if let msg = errorMessage { Text(msg) }
        }
    }

    private var nameField: some View {
        LabeledContent("Ad") {
            TextField("Zone adı", text: $editedName, onCommit: {
                let trimmed = editedName.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    manager.rename(id: zone.id, to: trimmed)
                } else {
                    editedName = zone.name
                }
            })
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 200)
        }
    }

    private var folderField: some View {
        LabeledContent("Klasör") {
            HStack(spacing: 6) {
                Text(zone.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 160, alignment: .leading)

                Button("Değiştir") { changeFolder() }
                    .controlSize(.small)
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 10) {
            Button {
                openInFinder()
            } label: {
                Label("Finder'da Aç", systemImage: "folder.badge.gearshape")
            }
            .controlSize(.small)
        }
    }

    private func changeFolder() {
        let panel = NSOpenPanel()
        panel.message = "Yeni hedef klasörü seçin"
        panel.prompt = "Seç"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        panel.begin { response in
            if response == .OK, let url = panel.url {
                do {
                    try manager.updatePath(id: zone.id, url: url)
                } catch {
                    errorMessage = "Klasör değiştirilemedi: \(error.localizedDescription)"
                }
            }
        }
    }

    private func openInFinder() {
        do {
            try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { url in
                NSWorkspace.shared.open(url)
            }
        } catch {
            errorMessage = "Klasör açılamadı: \(error.localizedDescription)"
        }
    }
}

@available(macOS 14.0, *)
private struct FoldersSettingsView: View {
    @ObservedObject private var manager = DropZoneManager.shared

    @State private var showingAddAlert = false
    @State private var newCategoryName = ""
    @State private var selectedURL: URL?
    @State private var errorMessage: String?
    @State private var expandedZoneID: UUID?

    var body: some View {
        Form {
            Section {
                folderListContent
            } header: {
                folderSectionHeader
            } footer: {
                Text("Finder'da dosya seçip ⌃⌥1–⌃⌥9 kısayollarıyla bu klasörlere gönderebilirsiniz. ⌘ ekleyerek kopyalama yapılır. Sıralama kısayol numarasını belirler. Satıra tıklayarak detayları düzenleyin.")
            }
        }
        .formStyle(.grouped)
        .alert("Klasöre ad verin", isPresented: $showingAddAlert) {
            TextField("Örn: İndirmeler, Proje Dosyaları…", text: $newCategoryName)
            Button("Vazgeç", role: .cancel) {
                newCategoryName = ""
                selectedURL = nil
            }
            Button("Ekle") {
                addNewZone()
            }
            .disabled(newCategoryName.trimmingCharacters(in: .whitespaces).isEmpty)
        } message: {
            Text("Seçilen klasör için kısa ve tanımlayıcı bir ad girin.")
        }
        .alert("Hata", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { errorMessage = nil }
        } message: {
            if let msg = errorMessage { Text(msg) }
        }
    }

    private func addNewZone() {
        if let url = selectedURL, !newCategoryName.isEmpty {
            do {
                try manager.addDropZone(name: newCategoryName, url: url)
            } catch {
                errorMessage = "Klasör eklenemedi: \(error.localizedDescription)"
            }
            newCategoryName = ""
            selectedURL = nil
        }
    }

    @ViewBuilder
    private var folderListContent: some View {
        if manager.dropZones.isEmpty && !manager.canUndo {
            ContentUnavailableView {
                Label("Hedef Klasör Yok", systemImage: "tray")
            } description: {
                Text("Dosya bırakmak için bir hedef klasör ekleyin.")
            } actions: {
                Button("Klasör Ekle", action: selectFolder)
            }
            .frame(height: 120)
        } else {
            ForEach(Array(manager.dropZones.enumerated()), id: \.element.id) { index, zone in
                VStack(spacing: 0) {
                    ZoneRowView(
                        zone: zone,
                        index: index,
                        isExpanded: expandedZoneID == zone.id,
                        onTap: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                expandedZoneID = expandedZoneID == zone.id ? nil : zone.id
                            }
                        },
                        onDelete: {
                            withAnimation { manager.remove(id: zone.id) }
                            if expandedZoneID == zone.id { expandedZoneID = nil }
                        }
                    )

                    if expandedZoneID == zone.id {
                        ZoneDetailView(zone: zone, index: index, manager: manager)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .onMove { source, destination in
                manager.dropZones.move(fromOffsets: source, toOffset: destination)
            }
        }
    }

    private var folderSectionHeader: some View {
        HStack {
            Text("Klasörler")
            Spacer()
            if manager.canUndo {
                Button(action: { withAnimation { _ = manager.undoLastRemove() } }) {
                    Label("Geri Al", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                }
                .transition(.opacity.combined(with: .scale))
            }
            Button(action: selectFolder) {
                Label("Ekle", systemImage: "plus")
                    .font(.caption)
            }
        }
    }

    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.message = "Hedef olarak eklenecek klasörü seçin"
        panel.prompt = "Seç"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        panel.begin { response in
            if response == .OK, let url = panel.url {
                self.selectedURL = url
                self.newCategoryName = ""
                self.showingAddAlert = true
            }
        }
    }
}

// MARK: - Transfer Geçmişi

@available(macOS 14.0, *)
private struct TransferHistoryView: View {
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
                    Text("En son \(min(records.count, 100)) transfer kaydı gösteriliyor.")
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

// MARK: - Hakkında

@available(macOS 14.0, *)
private struct AboutSettingsView: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        Form {
            Section {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: "arrow.up.to.line.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.linearGradient(
                            colors: [.accentColor, .accentColor.opacity(0.6)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Drive Up")
                            .font(.title2.weight(.semibold))
                        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                            Text("Sürüm \(version)")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        Text("Hızlı dosya taşıma ve organize etme aracı")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Uygulama")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Otomatik Güncelleme")
                        Text("GitHub üzerinden en son sürümü kontrol eder.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if updater.isDownloading {
                        VStack(alignment: .trailing, spacing: 4) {
                            ProgressView(value: updater.downloadProgress)
                                .frame(width: 100)
                            Text("İndiriliyor…")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else if updater.isChecking {
                        ProgressView()
                            .scaleEffect(0.7)
                            .frame(width: 28, height: 28)
                    } else {
                        Button("Kontrol Et") {
                            updater.checkForUpdates(manual: true)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            } header: {
                Text("Güncellemeler")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - İzinler

@available(macOS 14.0, *)
private struct PermissionRowView: View {
    let title: String
    let description: String
    let isGranted: Bool
    let action: () -> Void
    let actionLabel: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.title2)
                .foregroundStyle(isGranted ? .green : .red)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if !isGranted {
                Button(actionLabel, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            } else {
                Text("Aktif")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.green.opacity(0.12))
                    )
            }
        }
        .padding(.vertical, 4)
    }
}

@available(macOS 14.0, *)
private struct PermissionsSettingsView: View {
    @ObservedObject private var pm = PermissionManager.shared

    var body: some View {
        Form {
            Section {
                accessibilityRow
                notificationsRow
                automationRow
            } header: {
                permissionsHeader
            } footer: {
                permissionsFooter
            }
        }
        .formStyle(.grouped)
        .onAppear {
            pm.refreshAll()
        }
    }

    private var accessibilityRow: some View {
        PermissionRowView(
            title: "Erişilebilirlik",
            description: "Global kısayollar (⌃⌥1–⌃⌥9) için gerekli.",
            isGranted: pm.accessibilityGranted,
            action: {
                pm.requestAccessibility()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    pm.openAccessibilitySettings()
                }
            },
            actionLabel: "İzin Ver"
        )
    }

    private var notificationsRow: some View {
        PermissionRowView(
            title: "Bildirimler",
            description: "Dosya transfer bildirimleri ve hata uyarıları için gerekli.",
            isGranted: pm.notificationsGranted,
            action: {
                pm.requestNotifications()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if !pm.notificationsGranted {
                        pm.openNotificationSettings()
                    }
                }
            },
            actionLabel: "İzin Ver"
        )
    }

    private var automationRow: some View {
        PermissionRowView(
            title: "Otomasyon (Finder)",
            description: "Finder'daki seçili dosyalara kısayolla erişmek için gerekli.",
            isGranted: pm.automationGranted,
            action: {
                pm.requestAutomation()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    if !pm.automationGranted {
                        pm.openAutomationSettings()
                    }
                }
            },
            actionLabel: "İzin Ver"
        )
    }

    private var permissionsHeader: some View {
        HStack {
            Text("Sistem İzinleri")
            Spacer()
            Button {
                pm.refreshAll()
            } label: {
                Label("Yenile", systemImage: "arrow.clockwise")
                    .font(.caption)
            }
        }
    }

    @ViewBuilder
    private var permissionsFooter: some View {
        if pm.allGranted {
            Label("Tüm izinler verilmiş. Drive Up tam kapasitede çalışıyor.", systemImage: "checkmark.seal.fill")
                .font(.caption)
                .foregroundStyle(.green)
        } else {
            Label("\(pm.missingCount) izin eksik. Kısayollar ve bildirimler düzgün çalışmayabilir.", systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}

// MARK: - Preview

#Preview {
    if #available(macOS 14.0, *) {
        SettingsView()
    }
}
