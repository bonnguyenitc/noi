import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    let key: Int
    /// Carbon modifier flags.
    let modifiers: Int
    let label: String

    static let standard = Shortcut(key: kVK_Space, modifiers: optionKey, label: "⌥Space")

    enum Refusal: Error {
        case noModifier, commandOnly

        var reason: String {
            switch self {
            case .noModifier: String(localized: "Cần kèm ⌘, ⌥ hoặc ⌃.")
            case .commandOnly: String(localized: "⌘ đi một mình sẽ chặn lệnh của app khác, như ⌘V. Thêm ⌥, ⌃ hoặc ⇧.")
            }
        }
    }

    private static let keyNames: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    static func from(_ event: NSEvent) -> Result<Shortcut, Refusal> {
        let flags = event.modifierFlags
        guard !flags.isDisjoint(with: [.command, .option, .control]) else { return .failure(.noModifier) }
        guard flags.intersection([.command, .option, .control, .shift]) != .command else { return .failure(.commandOnly) }
        var modifiers = 0
        var label = ""
        for (flag, carbon, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")]
        where flags.contains(flag) {
            modifiers |= carbon
            label += symbol
        }
        let key = Int(event.keyCode)
        label += keyNames[key] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
        return .success(Shortcut(key: key, modifiers: modifiers, label: label))
    }
}
