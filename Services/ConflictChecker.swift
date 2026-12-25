import AppKit
import Carbon
import Foundation

/// Validates shortcuts against missing modifiers, macOS system shortcuts, app duplicates, and common conflicts.
struct ConflictChecker {
    enum ConflictType: Equatable {
        case systemBlocked(String)
        case inAppDuplicate(String)
        case potentialConflict(String)
        case noModifier
        case none
    }

    private struct ShortcutKey: Hashable {
        let keyCode: UInt16
        let modifiers: UInt

        init(keyCode: UInt16, modifiers: UInt) {
            self.keyCode = keyCode
            self.modifiers = NSEvent.ModifierFlags(rawValue: modifiers)
                .intersection(ShortcutBinding.relevantModifiers)
                .rawValue
        }
    }

    static func check(keyCode: UInt16, modifiers: UInt, excludingZoneID: UUID? = nil) -> ConflictType {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers).intersection(ShortcutBinding.relevantModifiers)
        if flags.isEmpty { return .noModifier }

        let key = ShortcutKey(keyCode: keyCode, modifiers: flags.rawValue)
        if let reason = systemBlocklist[key] {
            return .systemBlocked(reason)
        }

        for zone in DropZoneManager.shared.dropZones {
            if zone.id == excludingZoneID { continue }
            guard let binding = zone.shortcutBinding, binding.isEnabled else { continue }
            if binding.keyCode == keyCode && binding.normalizedModifiers == flags {
                return .inAppDuplicate(zone.name)
            }
        }

        if let warning = potentialConflicts[key] {
            return .potentialConflict(warning)
        }
        return .none
    }

    private static let systemBlocklist: [ShortcutKey: String] = {
        var list: [ShortcutKey: String] = [:]
        let cmd = NSEvent.ModifierFlags.command.rawValue
        let cmdShift = NSEvent.ModifierFlags([.command, .shift]).rawValue
        let ctrl = NSEvent.ModifierFlags.control.rawValue

        let cmdEntries: [(Int, String)] = [
            (kVK_ANSI_Q, "Uygulamadan Çık (⌘Q)"),
            (kVK_ANSI_W, "Pencere Kapat (⌘W)"),
            (kVK_ANSI_H, "Gizle (⌘H)"),
            (kVK_ANSI_M, "Küçült (⌘M)"),
            (kVK_ANSI_C, "Kopyala (⌘C)"),
            (kVK_ANSI_V, "Yapıştır (⌘V)"),
            (kVK_ANSI_X, "Kes (⌘X)"),
            (kVK_ANSI_Z, "Geri Al (⌘Z)"),
            (kVK_ANSI_A, "Tümünü Seç (⌘A)"),
            (kVK_ANSI_S, "Kaydet (⌘S)"),
            (kVK_ANSI_F, "Bul (⌘F)"),
            (kVK_ANSI_N, "Yeni (⌘N)"),
            (kVK_ANSI_O, "Aç (⌘O)"),
            (kVK_ANSI_P, "Yazdır (⌘P)"),
            (kVK_Tab, "Uygulama Değiştir (⌘Tab)"),
            (kVK_Space, "Spotlight (⌘Space)"),
            (kVK_ANSI_Comma, "Ayarlar (⌘,)")
        ]
        for (code, label) in cmdEntries {
            list[ShortcutKey(keyCode: UInt16(code), modifiers: cmd)] = label
        }

        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_Z), modifiers: cmdShift)] = "Yinele (⌘⇧Z)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_3), modifiers: cmdShift)] = "Ekran Görüntüsü (⌘⇧3)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_4), modifiers: cmdShift)] = "Alan Görüntüsü (⌘⇧4)"
        list[ShortcutKey(keyCode: UInt16(kVK_ANSI_5), modifiers: cmdShift)] = "Ekran Kaydı (⌘⇧5)"
        list[ShortcutKey(keyCode: UInt16(kVK_UpArrow), modifiers: ctrl)] = "Mission Control (⌃↑)"
        list[ShortcutKey(keyCode: UInt16(kVK_DownArrow), modifiers: ctrl)] = "App Exposé (⌃↓)"
        return list
    }()

    private static let potentialConflicts: [ShortcutKey: String] = {
        let cmd = NSEvent.ModifierFlags.command.rawValue
        let numberKeys = [
            kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3,
            kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
            kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9
        ]
        return Dictionary(uniqueKeysWithValues: numberKeys.map {
            (ShortcutKey(keyCode: UInt16($0), modifiers: cmd), "Finder veya tarayıcı sekme kısayolu ile çakışabilir")
        })
    }()
}
