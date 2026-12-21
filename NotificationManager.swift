import Foundation
import UserNotifications
import AppKit

class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        setupCategories()
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if granted {
                print("✅ Bildirim izni alındı.")
            } else if let error = error {
                print("❌ Bildirim izni hatası: \(error.localizedDescription)")
            }
        }
    }

    private func setupCategories() {
        let showAction = UNNotificationAction(identifier: "SHOW_IN_FINDER", title: "Finder'da Göster", options: [])
        let undoAction = UNNotificationAction(identifier: "UNDO_ACTION", title: "Geri Al", options: [.destructive])
        let category = UNNotificationCategory(
            identifier: "TRANSFER_SUCCESS",
            actions: [showAction, undoAction],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    func sendNotification(sourceURL: URL, destinationURL: URL, isCopy: Bool) {
        TransferLogger.shared.log(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy)

        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }

            let content = UNMutableNotificationContent()
            content.title = isCopy ? "Kopyalama Tamam" : "Taşıma Tamam"

            let folderName = destinationURL.deletingLastPathComponent().lastPathComponent
            let fileName = destinationURL.lastPathComponent
            content.body = "\"\(fileName)\" → \(folderName)"
            content.sound = .default
            content.categoryIdentifier = "TRANSFER_SUCCESS"
            content.userInfo = [
                "sourcePath": sourceURL.path,
                "destinationPath": destinationURL.path,
                "isCopy": isCopy
            ]

            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request) { error in
                if let error { print("❌ Bildirim gönderilemedi: \(error.localizedDescription)") }
            }
        }
    }

    func sendInfoNotification(title: String, body: String) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            self.sendSimpleNotification(title: title, body: body, isCritical: false)
        }
    }

    func sendErrorNotification(title: String, body: String) {
        sendSimpleNotification(title: title, body: body, isCritical: true)
    }

    private func sendSimpleNotification(title: String, body: String, isCritical: Bool) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = isCritical ? .defaultCritical : .default

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { print("❌ Bildirim gönderilemedi: \(error.localizedDescription)") }
        }
    }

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
        case "SHOW_IN_FINDER", UNNotificationDefaultActionIdentifier:
            NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
        case "UNDO_ACTION":
            _ = undoTransfer(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy, sendResultNotification: true)
        default:
            break
        }

        completionHandler()
    }

    @discardableResult
    func undoTransfer(
        sourceURL: URL,
        destinationURL: URL,
        isCopy: Bool,
        sendResultNotification: Bool = true
    ) -> Result<Void, Error> {
        let fileManager = FileManager.default
        let fileName = destinationURL.lastPathComponent

        do {
            guard fileManager.fileExists(atPath: destinationURL.path) else {
                let err = NSError(
                    domain: "com.driveup.undo",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "\"\(fileName)\" hedef konumda bulunamadı."]
                )
                if sendResultNotification {
                    sendSimpleNotification(title: "Geri Alma Başarısız", body: err.localizedDescription, isCritical: true)
                }
                return .failure(err)
            }

            if isCopy {
                try fileManager.removeItem(at: destinationURL)
                if sendResultNotification {
                    sendSimpleNotification(title: "Geri Alma Başarılı", body: "\"\(fileName)\" kopyası silindi.", isCritical: false)
                }
            } else {
                try fileManager.moveItem(at: destinationURL, to: sourceURL)
                if sendResultNotification {
                    sendSimpleNotification(title: "Geri Alma Başarılı", body: "\"\(fileName)\" orijinal konumuna geri taşındı.", isCritical: false)
                }
            }
            return .success(())
        } catch {
            if sendResultNotification {
                sendSimpleNotification(
                    title: "Geri Alma Başarısız",
                    body: "\"\(fileName)\" geri alınamadı: \(error.localizedDescription)",
                    isCritical: true
                )
            }
            return .failure(error)
        }
    }
}
