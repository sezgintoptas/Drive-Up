import SwiftUI
import ServiceManagement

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

final class SettingsNavigationState: ObservableObject {
    static let shared = SettingsNavigationState()
    @Published var selectedTab: SettingsTab = .general
    private init() {}
}

@available(macOS 14.0, *)
struct SettingsView: View {
    @ObservedObject private var navigation = SettingsNavigationState.shared

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $navigation.selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 220)
        } detail: {
            detailView(for: navigation.selectedTab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(width: 650, height: 450)
    }

    @ViewBuilder
    private func detailView(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:     GeneralSettingsView()
        case .folders:     FoldersSettingsView()
        case .permissions: PermissionsSettingsView()
        case .history:     TransferHistoryView()
        case .about:       AboutSettingsView()
        }
    }
}

@available(macOS 14.0, *)
private struct GeneralSettingsView: View {
    @State private var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @State private var conflictPolicy: TransferConflictPolicy = TransferConflictPolicy.current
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

            Section {
                Picker("İsim Çakışması", selection: $conflictPolicy) {
                    ForEach(TransferConflictPolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                .onChange(of: conflictPolicy) { _, newPolicy in
                    TransferConflictPolicy.current = newPolicy
                }

                Text(conflictPolicy.descriptionText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Transfer Davranışı")
            }

            WatchedFoldersSectionView()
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

#Preview {
    if #available(macOS 14.0, *) {
        SettingsView()
    }
}
