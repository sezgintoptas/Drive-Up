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
        // Geri alma eylemi genellikle yıkıcı (destructive) olarak işaretlenir.
        let undoAction = UNNotificationAction(identifier: "UNDO_ACTION", title: "Geri Al", options: [.destructive])
        
        let category = UNNotificationCategory(identifier: "TRANSFER_SUCCESS", actions: [showAction, undoAction], intentIdentifiers: [], options: [])
        
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }
    
    func sendNotification(sourceURL: URL, destinationURL: URL, isCopy: Bool) {
        // Transfer geçmişine kaydet
        TransferLogger.shared.log(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy)

        // HIG patterns/managing-notifications.md: just-in-time izin
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            
            let content = UNMutableNotificationContent()
            content.title = isCopy ? "Kopyalama Tamam" : "Taşıma Tamam"
            
            let folderName = destinationURL.deletingLastPathComponent().lastPathComponent
            let fileName = destinationURL.lastPathComponent
            
            // HIG writing/feedback.md: net sonuç + konum bilgisi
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
    
    // Uygulama odaktayken bildirimin banner olarak gösterilmesine izin ver
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    
    // Kullanıcı bildirime tıkladığında veya butonlardan birini seçtiğinde çağrılır
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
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
            // Dosyanın olduğu klasörü Finder ile açıp dosyayı seçili duruma (highlight) getiriyoruz.
            NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
            
        case "UNDO_ACTION":
            undoTransfer(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy)
            
        default:
            break
        }
        
        completionHandler()
    }
    
    private func undoTransfer(sourceURL: URL, destinationURL: URL, isCopy: Bool) {
        let fileManager = FileManager.default
        let fileName = destinationURL.lastPathComponent
        
        do {
            if isCopy {
                // Kopyalama geri alma: Yeni oluşturulan dosyayı sil
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.removeItem(at: destinationURL)
                    print("🔄 Geri Al: Kopyalanan dosya silindi.")
                    sendUndoResultNotification(
                        success: true,
                        title: "Geri Alma Başarılı",
                        body: "\"\(fileName)\" kopyası silindi."
                    )
                }
            } else {
                // Taşıma geri alma: Dosyayı orijinal eski konumuna geri yükle
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.moveItem(at: destinationURL, to: sourceURL)
                    print("🔄 Geri Al: Dosya orijinal konumuna geri taşındı.")
                    sendUndoResultNotification(
                        success: true,
                        title: "Geri Alma Başarılı",
                        body: "\"\(fileName)\" orijinal konumuna geri taşındı."
                    )
                }
            }
        } catch {
            print("❌ Geri Al işlemi başarısız oldu: \(error.localizedDescription)")
            sendUndoResultNotification(
                success: false,
                title: "Geri Alma Başarısız",
                body: "\"\(fileName)\" geri alınamadı: \(error.localizedDescription)"
            )
        }
    }
    
    private func sendUndoResultNotification(success: Bool, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = success ? .default : UNNotificationSound.defaultCritical
        
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("❌ Geri alma bildirimi gönderilemedi: \(error.localizedDescription)")
            }
        }
    }
}
