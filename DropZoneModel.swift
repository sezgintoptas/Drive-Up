import Foundation
import Combine
import Carbon
import AppKit

// MARK: - Kısayol Bağlama Modeli

struct ShortcutBinding: Codable, Equatable {
    var keyCode: UInt16          // Carbon key code (kVK_ANSI_1 = 18, vb.)
    var modifierFlags: UInt      // NSEvent.ModifierFlags raw value
    var isEnabled: Bool = true   // Kısayol aktif mi?

    /// İnsan-okunur etiket oluşturur: "⌃⌥1", "⌘⇧F" gibi
    var displayLabel: String {
        var parts: [String] = []
        let flags = NSEvent.ModifierFlags(rawValue: modifierFlags)
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option)  { parts.append("⌥") }
        if flags.contains(.shift)   { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    /// Carbon key code → okunur tuş adı
    private static func keyName(for keyCode: UInt16) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_F1:  return "F1"
        case kVK_F2:  return "F2"
        case kVK_F3:  return "F3"
        case kVK_F4:  return "F4"
        case kVK_F5:  return "F5"
        case kVK_F6:  return "F6"
        case kVK_F7:  return "F7"
        case kVK_F8:  return "F8"
        case kVK_F9:  return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        case kVK_Space:  return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab:    return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_Escape: return "⎋"
        case kVK_UpArrow:    return "↑"
        case kVK_DownArrow:  return "↓"
        case kVK_LeftArrow:  return "←"
        case kVK_RightArrow: return "→"
        default: return "?"
        }
    }

    /// Belirtilen zone indeksi için varsayılan kısayol (⌃⌥1–⌃⌥9)
    static func defaultBinding(for index: Int) -> ShortcutBinding? {
        guard index < 9 else { return nil }
        let keyCodes: [UInt16] = [
            UInt16(kVK_ANSI_1), UInt16(kVK_ANSI_2), UInt16(kVK_ANSI_3),
            UInt16(kVK_ANSI_4), UInt16(kVK_ANSI_5), UInt16(kVK_ANSI_6),
            UInt16(kVK_ANSI_7), UInt16(kVK_ANSI_8), UInt16(kVK_ANSI_9)
        ]
        let flags: NSEvent.ModifierFlags = [.control, .option]
        return ShortcutBinding(keyCode: keyCodes[index], modifierFlags: flags.rawValue)
    }
}

// MARK: - Drop Zone Modeli

struct DropZone: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var path: String
    var bookmarkData: Data
    var shortcutBinding: ShortcutBinding?  // nil = varsayılan (⌃⌥N)
}

// MARK: - Drop Zone Yöneticisi

class DropZoneManager: ObservableObject {
    static let shared = DropZoneManager()

    @Published var dropZones: [DropZone] = [] {
        didSet { save() }
    }

    private let defaultsKey = "driveUpDropZones"

    // HIG patterns/undo-and-redo.md:
    // Silme işlemleri geri alınabilir olmalı — "Are you sure?" yerine undo tercih edilir.
    // Son silinen zone burada saklanır.
    private(set) var lastRemovedZone: (zone: DropZone, index: Int)?

    private init() {
        load()
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(dropZones) {
            UserDefaults.standard.set(encoded, forKey: defaultsKey)
        }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([DropZone].self, from: data) {
            dropZones = decoded
        }
    }

    func addDropZone(name: String, url: URL) throws {
        let bookmarkData = try BookmarkHelper.shared.createBookmark(for: url)
        let newZone = DropZone(name: name, path: url.path, bookmarkData: bookmarkData)
        dropZones.append(newZone)
        lastRemovedZone = nil
    }

    /// Silme işlemi — geri alınabilir (HIG undo pattern)
    func remove(id: UUID) {
        if let index = dropZones.firstIndex(where: { $0.id == id }) {
            lastRemovedZone = (zone: dropZones[index], index: index)
            dropZones.remove(at: index)
        }
    }

    /// HIG undo: silinen zone'u orijinal konumuna geri ekle
    @discardableResult
    func undoLastRemove() -> Bool {
        guard let removed = lastRemovedZone else { return false }
        let insertIndex = min(removed.index, dropZones.endIndex)
        dropZones.insert(removed.zone, at: insertIndex)
        lastRemovedZone = nil
        return true
    }

    /// Stale bookmark yenilendiğinde ilgili zone'un bookmark datasını güncelle
    func updateBookmark(for url: URL, newData: Data) {
        if let index = dropZones.firstIndex(where: { $0.path == url.path }) {
            dropZones[index].bookmarkData = newData
        }
    }

    /// Zone ismini güncelle
    func rename(id: UUID, to newName: String) {
        if let index = dropZones.firstIndex(where: { $0.id == id }) {
            dropZones[index].name = newName
        }
    }

    /// Zone hedef klasörünü güncelle
    func updatePath(id: UUID, url: URL) throws {
        guard let index = dropZones.firstIndex(where: { $0.id == id }) else { return }
        let bookmarkData = try BookmarkHelper.shared.createBookmark(for: url)
        dropZones[index].path = url.path
        dropZones[index].bookmarkData = bookmarkData
    }

    /// Zone kısayolunu güncelle
    func updateShortcut(id: UUID, binding: ShortcutBinding?) {
        if let index = dropZones.firstIndex(where: { $0.id == id }) {
            dropZones[index].shortcutBinding = binding
        }
    }

    /// Belirtilen zone'un kısayolunu döndürür (nil = kısayol yok)
    func effectiveBinding(for zoneID: UUID) -> ShortcutBinding? {
        guard let index = dropZones.firstIndex(where: { $0.id == zoneID }) else { return nil }
        return dropZones[index].shortcutBinding
    }

    var canUndo: Bool { lastRemovedZone != nil }
}
