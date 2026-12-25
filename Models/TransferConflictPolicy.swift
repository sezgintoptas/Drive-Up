import AppKit
import Foundation

/// Defines how Drive Up handles name collisions at the destination folder.
enum TransferConflictPolicy: String, CaseIterable, Identifiable {
    case rename
    case overwrite
    case skip
    case ask

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rename: "Otomatik Yeniden Adlandır"
        case .overwrite: "Üzerine Yaz"
        case .skip: "Atla"
        case .ask: "Her Seferinde Sor"
        }
    }

    var descriptionText: String {
        switch self {
        case .rename: "Mevcut dosyayı korur, yeni dosyaya tarih eki ekler."
        case .overwrite: "Aktarım tamamlandıktan sonra hedefteki dosyayı güvenle yenisiyle değiştirir."
        case .skip: "Çakışan dosyayı aktarmadan bırakır."
        case .ask: "Çakışma olduğunda ne yapılacağını sorar."
        }
    }

    private static let defaultsKey = "driveUpConflictPolicy"

    static var current: TransferConflictPolicy {
        get {
            guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
                  let policy = TransferConflictPolicy(rawValue: raw) else {
                return .rename
            }
            return policy
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
        }
    }

    static func promptUser(fileName: String, destinationFolderName: String) -> TransferConflictPolicy {
        var chosen: TransferConflictPolicy = .rename

        let work = {
            let alert = NSAlert()
            alert.messageText = "Dosya Zaten Mevcut"
            alert.informativeText = "\"\(destinationFolderName)\" klasöründe \"\(fileName)\" adlı bir öğe zaten var. Ne yapmak istersiniz?"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Yeniden Adlandır")
            alert.addButton(withTitle: "Üzerine Yaz")
            alert.addButton(withTitle: "Atla")

            NSApp.activate(ignoringOtherApps: true)
            switch alert.runModal() {
            case .alertFirstButtonReturn: chosen = .rename
            case .alertSecondButtonReturn: chosen = .overwrite
            default: chosen = .skip
            }
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.sync(execute: work)
        }

        return chosen
    }
}
