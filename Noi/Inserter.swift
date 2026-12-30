import AppKit
import Carbon.HIToolbox

/// Types text at the cursor of the frontmost app by pasting it, then puts the clipboard back.
@MainActor
enum Inserter {
    enum Outcome { case inserted, needsPermission, secureField }

    private static var restore: Task<Void, Never>?

    static func insert(_ text: String) async -> Outcome {
        await restore?.value // the clipboard still holds our last text until then
        let board = NSPasteboard.general
        let blocked: Outcome? = !CGPreflightPostEventAccess() ? .needsPermission : IsSecureEventInputEnabled() ? .secureField : nil
        if let blocked {
            // a password field gets nothing, and neither does the clipboard
            if blocked == .needsPermission { copy(text) }
            return blocked
        }
        let saved = (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
        copy(text)
        board.setString("", forType: .init("org.nspasteboard.TransientType")) // clipboard managers skip it
        let ours = board.changeCount
        // shortcut: the key at V's US position, look it up in the layout if Dvorak users appear
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
            event?.flags = .maskCommand // not Option, which may still be held
            event?.post(tap: .cghidEventTap)
        }
        restore = Task {
            try? await Task.sleep(for: .milliseconds(500)) // apps read the clipboard some time after the keystroke
            guard board.changeCount == ours else { return }
            board.clearContents()
            if !saved.isEmpty { board.writeObjects(saved) }
        }
        return .inserted
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
