import ServiceManagement
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "Genel"
    case folders = "Hedef Klasörler"
    case permissions = "İzinler"
    case history = "Transfer Geçmişi"
    case about = "Hakkında"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .folders: "folder"
        case .permissions: "lock.shield"
        case .history: "clock.arrow.circlepath"
        case .about: "info.circle"
        }
    }
}

final class SettingsNavigationState: ObservableObject {
    static let shared = SettingsNavigationState()
    @Published var selectedTab: SettingsTab = .general
    private init() {}
}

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
        .frame(width: 660, height: 460)
    }

    @ViewBuilder
    private func detailView(for tab: SettingsTab) -> some View {
        switch tab {
        case .general: GeneralSettingsView()
        case .folders: FoldersSettingsView()
        case .permissions: PermissionsSettingsView()
        case .history: TransferHistoryView()
        case .about: AboutSettingsView()
        }
    }
}

private struct GeneralSettingsView: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var conflictPolicy = TransferConflictPolicy.current
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section("Başlangıç") {
                Toggle(isOn: $launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Giriş Yaparken Aç")
                        Text("macOS oturumu açıldığında Drive Up otomatik başlar.")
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
            }

            Section("Transfer Davranışı") {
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
            }

            WatchedFoldersSectionView()
        }
        .formStyle(.grouped)
        .errorAlert(message: $errorMessage)
    }
}

private struct AboutSettingsView: View {
    @ObservedObject private var updater = Updater.shared

    private var versionText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "Sürüm \(short) (\(build))"
    }

    var body: some View {
        Form {
            Section("Uygulama") {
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
                        Text(versionText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Text("Hızlı dosya taşıma ve düzenleme aracı")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Güncellemeler") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Güncelleme Denetimi")
                        Text("Yalnızca tıkladığınızda denetler, indirip doğrular ve otomatik kurar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    updateActionView
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private var updateActionView: some View {
        if updater.isInstalling {
            HStack(spacing: 6) {
                ProgressView().scaleEffect(0.7)
                Text("Kuruluyor…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else if updater.isDownloading {
            VStack(alignment: .trailing, spacing: 4) {
                ProgressView(value: updater.downloadProgress)
                    .frame(width: 110)
                Text("İndiriliyor… %\(Int(updater.downloadProgress * 100))")
                    .font(.caption2.monospacedDigit())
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
}

#Preview {
    SettingsView()
}
