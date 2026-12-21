import SwiftUI

@available(macOS 14.0, *)
struct PermissionsSettingsView: View {
    @ObservedObject private var pm = PermissionManager.shared

    var body: some View {
        Form {
            Section {
                PermissionRowView(
                    title: "Erişilebilirlik",
                    description: "Global kısayollar için gerekli.",
                    isGranted: pm.accessibilityGranted,
                    action: {
                        pm.requestAccessibility()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            pm.openAccessibilitySettings()
                        }
                    },
                    actionLabel: "İzin Ver"
                )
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
            } header: {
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
            } footer: {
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
        .formStyle(.grouped)
        .onAppear {
            pm.refreshAll()
        }
    }
}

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
