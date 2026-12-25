import AppKit
import Foundation
import UserNotifications

/// Manages macOS notifications, action callbacks, and undo handling.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private enum ActionID {
        static let showInFinder = "SHOW_IN_FINDER"
        static let undo = "UNDO_ACTION"
        static let transferCategory = "TRANSFER_SUCCESS"
    }

    private override init() {
        super.init()
    }

    func configure() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let showAction = UNNotificationAction(identifier: ActionID.showInFinder, title: "Finder'da Göster", options: [])
        let undoAction = UNNotificationAction(identifier: ActionID.undo, title: "Geri Al", options: [.destructive])
        let category = UNNotificationCategory(
            identifier: ActionID.transferCategory,
            actions: [showAction, undoAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func sendTransferSuccess(sourceURL: URL, destinationURL: URL, isCopy: Bool) {
        TransferLogger.shared.log(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy)

        sendIfAuthorized {
            let content = UNMutableNotificationContent()
            content.title = isCopy ? "Kopyalama Tamam" : "Taşıma Tamam"
            content.body = "\"\(destinationURL.lastPathComponent)\" → \(destinationURL.deletingLastPathComponent().lastPathComponent)"
            content.sound = .default
            content.categoryIdentifier = ActionID.transferCategory
            content.userInfo = [
                "sourcePath": sourceURL.path,
                "destinationPath": destinationURL.path,
                "isCopy": isCopy
            ]
            return content
        }
    }

    func sendInfoNotification(title: String, body: String) {
        sendIfAuthorized {
            self.makeSimpleContent(title: title, body: body, isCritical: false)
        }
    }

    func sendErrorNotification(title: String, body: String) {
        sendIfAuthorized {
            self.makeSimpleContent(title: title, body: body, isCritical: true)
        }
    }

    private func sendIfAuthorized(contentBuilder: @escaping () -> UNMutableNotificationContent) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: contentBuilder(), trigger: nil)
            center.add(request, withCompletionHandler: nil)
        }
    }

    private func makeSimpleContent(title: String, body: String, isCritical: Bool) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = isCritical ? .defaultCritical : .default
        return content
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        guard let sourcePath = userInfo["sourcePath"] as? String,
              let destinationPath = userInfo["destinationPath"] as? String,
              let isCopy = userInfo["isCopy"] as? Bool else {
            completionHandler()
            return
        }

        let sourceURL = URL(fileURLWithPath: sourcePath)
        let destinationURL = URL(fileURLWithPath: destinationPath)

        switch response.actionIdentifier {
        case ActionID.showInFinder, UNNotificationDefaultActionIdentifier:
            NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
        case ActionID.undo:
            let result = undoTransfer(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy, sendResultNotification: true)
            if case .success = result {
                TransferLogger.shared.markUndone(sourcePath: sourcePath, destinationPath: destinationPath)
            }
        default:
            break
        }

        completionHandler()
    }

    // MARK: - Undo

    @discardableResult
    func undoTransfer(
        sourceURL: URL,
        destinationURL: URL,
        isCopy: Bool,
        sendResultNotification: Bool = true
    ) -> Result<Void, Error> {
        let fm = FileManager.default
        let fileName = destinationURL.lastPathComponent

        do {
            guard fm.fileExists(atPath: destinationURL.path) else {
                let err = NSError(
                    domain: "com.driveup.undo",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "\"\(fileName)\" hedef konumda bulunamadı."]
                )
                if sendResultNotification {
                    sendErrorNotification(title: "Geri Alma Başarısız", body: err.localizedDescription)
                }
                return .failure(err)
            }

            if isCopy {
                try fm.removeItem(at: destinationURL)
                if sendResultNotification {
                    sendInfoNotification(title: "Geri Alma Başarılı", body: "\"\(fileName)\" kopyası silindi.")
                }
            } else {
                if fm.fileExists(atPath: sourceURL.path) {
                    let err = NSError(
                        domain: "com.driveup.undo",
                        code: 409,
                        userInfo: [NSLocalizedDescriptionKey: "Orijinal konumda aynı adlı bir öğe zaten var."]
                    )
                    if sendResultNotification {
                        sendErrorNotification(title: "Geri Alma Başarısız", body: err.localizedDescription)
                    }
                    return .failure(err)
                }
                try fm.moveItem(at: destinationURL, to: sourceURL)
                if sendResultNotification {
                    sendInfoNotification(title: "Geri Alma Başarılı", body: "\"\(fileName)\" orijinal konumuna geri taşındı.")
                }
            }
            return .success(())
        } catch {
            if sendResultNotification {
                sendErrorNotification(title: "Geri Alma Başarısız", body: "\"\(fileName)\" geri alınamadı: \(error.localizedDescription)")
            }
            return .failure(error)
        }
    }
}
