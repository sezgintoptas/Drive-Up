import Foundation
import AppKit

/// Defines how Drive Up behaves when a file with the same name already exists at the destination.
enum TransferConflictPolicy: String, CaseIterable, Identifiable {
    case rename
    case overwrite
    case skip
    case ask

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rename:    return "Otomatik Yeniden Adlandır"
        case .overwrite: return "Üzerine Yaz"
        case .skip:      return "Atla"
        case .ask:       return "Her Seferinde Sor"
        }
    }

    var descriptionText: String {
        switch self {
        case .rename:    return "Mevcut dosyayı korur, yeni dosyaya tarih eki ekler."
        case .overwrite: return "Hedefteki aynı adlı dosyayı yenisiyle değiştirir."
        case .skip:      return "Çakışan dosyayı aktarmadan bırakır."
        case .ask:       return "Çakışma olduğunda ne yapılacağını sorar."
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

    /// Presents a synchronous choice dialog on the main thread when policy is `.ask`.
    static func promptUser(fileName: String, destinationFolderName: String) -> TransferConflictPolicy {
        var chosen: TransferConflictPolicy = .rename
        let work = {
            let alert = NSAlert()
            alert.messageText = "Dosya Zaten Mevcut"
            alert.informativeText = "\"\(destinationFolderName)\" klasöründe \"\(fileName)\" adlı bir dosya zaten var. Ne yapmak istersiniz?"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Yeniden Adlandır")
            alert.addButton(withTitle: "Üzerine Yaz")
            alert.addButton(withTitle: "Atla")

            NSApp.activate(ignoringOtherApps: true)
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                chosen = .rename
            case .alertSecondButtonReturn:
                chosen = .overwrite
            default:
                chosen = .skip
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
