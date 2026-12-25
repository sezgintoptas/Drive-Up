import AppKit
import Carbon
import Foundation

// MARK: - Shortcut Binding Model

struct ShortcutBinding: Codable, Equatable {
    static let relevantModifiers: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    var keyCode: UInt16
    var modifierFlags: UInt
    var isEnabled: Bool = true

    var normalizedModifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierFlags).intersection(Self.relevantModifiers)
    }

    var displayLabel: String {
        let flags = normalizedModifiers
        var parts: [String] = []
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option) { parts.append("⌥") }
        if flags.contains(.shift) { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    private static let keyNames: [Int: String] = [
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
        kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
        kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
        kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
        kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
        kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
        kVK_ANSI_Z: "Z",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_LeftArrow: "←", kVK_RightArrow: "→"
    ]

    private static func keyName(for keyCode: UInt16) -> String {
        keyNames[Int(keyCode)] ?? "?"
    }
}

// MARK: - Drop Zone Model

struct DropZone: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var path: String
    var bookmarkData: Data
    var shortcutBinding: ShortcutBinding?
}

// MARK: - Drop Zone Manager

final class DropZoneManager: ObservableObject {
    static let shared = DropZoneManager()

    @Published var dropZones: [DropZone] = [] {
        didSet {
            save()
            NotificationCenter.default.post(name: .dropZonesDidChange, object: nil)
        }
    }

    private let defaultsKey = "driveUpDropZones"
    private(set) var lastRemovedZone: (zone: DropZone, index: Int)?

    var canUndo: Bool { lastRemovedZone != nil }

    private init() {
        load()
    }

    func addDropZone(name: String, url: URL) throws {
        let bookmarkData = try BookmarkHelper.shared.createBookmark(for: url)
        let newZone = DropZone(name: name, path: url.path, bookmarkData: bookmarkData)
        dropZones.append(newZone)
        lastRemovedZone = nil
    }

    func remove(id: UUID) {
        guard let index = dropZones.firstIndex(where: { $0.id == id }) else { return }
        lastRemovedZone = (zone: dropZones[index], index: index)
        dropZones.remove(at: index)
    }

    @discardableResult
    func undoLastRemove() -> Bool {
        guard let removed = lastRemovedZone else { return false }
        let insertIndex = min(removed.index, dropZones.endIndex)
        dropZones.insert(removed.zone, at: insertIndex)
        lastRemovedZone = nil
        return true
    }

    func updateBookmark(forID id: UUID, newData: Data) {
        guard let index = dropZones.firstIndex(where: { $0.id == id }) else { return }
        dropZones[index].bookmarkData = newData
    }

    func rename(id: UUID, to newName: String) {
        guard let index = dropZones.firstIndex(where: { $0.id == id }) else { return }
        dropZones[index].name = newName
    }

    func updatePath(id: UUID, url: URL) throws {
        guard let index = dropZones.firstIndex(where: { $0.id == id }) else { return }
        let bookmarkData = try BookmarkHelper.shared.createBookmark(for: url)
        dropZones[index].path = url.path
        dropZones[index].bookmarkData = bookmarkData
    }

    func updateShortcut(id: UUID, binding: ShortcutBinding?) {
        guard let index = dropZones.firstIndex(where: { $0.id == id }) else { return }
        dropZones[index].shortcutBinding = binding
    }

    private func save() {
        guard let encoded = try? JSONEncoder().encode(dropZones) else { return }
        UserDefaults.standard.set(encoded, forKey: defaultsKey)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([DropZone].self, from: data) else {
            return
        }
        dropZones = decoded
    }
}

extension Notification.Name {
    static let dropZonesDidChange = Notification.Name("driveUp.dropZonesDidChange")
}
