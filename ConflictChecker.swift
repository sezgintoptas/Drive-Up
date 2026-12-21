import Foundation
import AppKit
import Carbon

/// Kısayol çakışma kontrolü — sistem kısayolları, uygulama içi tekrarlar ve potansiyel çakışmalar.
struct ConflictChecker {

    enum ConflictType: Equatable {
        case systemBlocked(String)     // macOS sistem kısayolu — atanamaz
        case inAppDuplicate(String)    // Başka zone'a atanmış — uyarı ile değiştirilir
        case potentialConflict(String) // Yaygın kısayol — uyarı ama izin ver
        case noModifier                // Modifier tuşu yok — atanamaz
        case none                      // Çakışma yok
    }

    /// Verilen kısayol için çakışma kontrolü yapar.
    /// - Parameters:
    ///   - keyCode: Carbon key code
    ///   - modifiers: NSEvent.ModifierFlags.rawValue
    ///   - excludingZoneID: Bu zone'un kendi kısayolunu güncelliyorsak, kendini hariç tut
    /// - Returns: Çakışma türü
    static func check(keyCode: UInt16, modifiers: UInt, excludingZoneID: UUID? = nil) -> ConflictType {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
            .intersection([.command, .control, .option, .shift])

        // 1. Modifier zorunluluğu — en az bir modifier tuşu olmalı
        if flags.isEmpty {
            return .noModifier
        }

        // 2. Bilinen macOS sistem kısayolları blocklist kontrolü
        if let reason = systemBlocklist[ShortcutKey(keyCode: keyCode, modifiers: flags.rawValue)] {
            return .systemBlocked(reason)
        }

        // 3. Uygulama içi çakışma kontrolü
        let zones = DropZoneManager.shared.dropZones
        for (index, zone) in zones.enumerated() {
            if let excludeID = excludingZoneID, zone.id == excludeID { continue }

            let binding = zone.shortcutBinding
            guard let binding = binding, binding.isEnabled else { continue }

            let existingFlags = NSEvent.ModifierFlags(rawValue: binding.modifierFlags)
                .intersection([.command, .control, .option, .shift])

            if binding.keyCode == keyCode && existingFlags == flags {
                return .inAppDuplicate(zone.name)
            }
        }

        // 4. Potansiyel çakışma kontrolü (yaygın kısayollar)
        if let warning = potentialConflicts[ShortcutKey(keyCode: keyCode, modifiers: flags.rawValue)] {
            return .potentialConflict(warning)
        }

        return .none
    }

    // MARK: - Blocklist Yapısı

    private struct ShortcutKey: Hashable {
        let keyCode: UInt16
        let modifiers: UInt

        init(keyCode: UInt16, modifiers: UInt) {
            self.keyCode = keyCode
            // Sadece device-independent modifier bitlerini karşılaştır
            self.modifiers = NSEvent.ModifierFlags(rawValue: modifiers)
                .intersection([.command, .control, .option, .shift]).rawValue
        }
    }

    // MARK: - macOS Sistem Kısayolları (Atanamaz)

    private static let systemBlocklist: [ShortcutKey: String] = {
        var list: [ShortcutKey: String] = [:]
        let cmd = NSEvent.ModifierFlags.command.rawValue
        let cmdShift = NSEvent.ModifierFlags([.command, .shift]).rawValue
        let ctrl = NSEvent.ModifierFlags.control.rawValue

        // ⌘ + Temel tuşlar
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_Q), modifiers: cmd)] = "Uygulamadan Çık (⌘Q)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_W), modifiers: cmd)] = "Pencere Kapat (⌘W)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_H), modifiers: cmd)] = "Gizle (⌘H)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_M), modifiers: cmd)] = "Küçült (⌘M)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_C), modifiers: cmd)] = "Kopyala (⌘C)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_V), modifiers: cmd)] = "Yapıştır (⌘V)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_X), modifiers: cmd)] = "Kes (⌘X)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_Z), modifiers: cmd)] = "Geri Al (⌘Z)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_A), modifiers: cmd)] = "Tümünü Seç (⌘A)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_S), modifiers: cmd)] = "Kaydet (⌘S)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_F), modifiers: cmd)] = "Bul (⌘F)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_N), modifiers: cmd)] = "Yeni (⌘N)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_O), modifiers: cmd)] = "Aç (⌘O)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_P), modifiers: cmd)] = "Yazdır (⌘P)"
        list[ShortcutKey(keyCode: UInt16(kVK_Tab), modifiers: cmd)]    = "Uygulama Değiştir (⌘Tab)"
        list[ShortcutKey(keyCode: UInt16(kVK_Space), modifiers: cmd)]  = "Spotlight (⌘Space)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_Comma), modifiers: cmd)] = "Ayarlar (⌘,)"

        // ⌘⇧ + Tuşlar
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_Z), modifiers: cmdShift)] = "Yinele (⌘⇧Z)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_3), modifiers: cmdShift)] = "Ekran Görüntüsü (⌘⇧3)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_4), modifiers: cmdShift)] = "Alan Görüntüsü (⌘⇧4)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_5), modifiers: cmdShift)] = "Ekran Kaydı (⌘⇧5)"

        // ⌃ + Ok tuşları (Mission Control)
        list[ShortcutKey(keyCode: UInt16(kVK_UpArrow), modifiers: ctrl)]    = "Mission Control (⌃↑)"
        list[ShortcutKey(keyCode: UInt16(kVK_DownArrow), modifiers: ctrl)]  = "App Exposé (⌃↓)"

        return list
    }()

    // MARK: - Potansiyel Çakışmalar (Uyarı ama İzin Ver)

    private static let potentialConflicts: [ShortcutKey: String] = {
        var list: [ShortcutKey: String] = [:]
        let cmd = NSEvent.ModifierFlags.command.rawValue

        // Finder ve tarayıcılar ⌘1–⌘9 kullanır
        let numberKeyCodes: [UInt16] = [
            UInt16(kVK_ANSI_1), UInt16(kVK_ANSI_2), UInt16(kVK_ANSI_3),
            UInt16(kVK_ANSI_4), UInt16(kVK_ANSI_5), UInt16(kVK_ANSI_6),
            UInt16(kVK_ANSI_7), UInt16(kVK_ANSI_8), UInt16(kVK_ANSI_9)
        ]
        for kc in numberKeyCodes {
            list[ShortcutKey(keyCode: kc, modifiers: cmd)] = "Finder/tarayıcı sekme kısayolu ile çakışabilir"
        }

        // F11 — Masaüstünü Göster
        list[ShortcutKey(keyCode: UInt16(kVK_F11), modifiers: 0)] = "Masaüstünü Göster (F11)"

        return list
    }()
}
