import SwiftUI

@main
struct NoiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            MenuIcon(listening: model.phase == .listening)
        }
        Settings { SettingsView(model: model) }
        Window("Gói dịch", id: "languagePack") { LanguagePackView(model: model) }
            .windowResizability(.contentSize)
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let reopened = Notification.Name("NoiReopened")

    /// Opening Noi again shows the settings: its icon may be hidden in a crowded menu bar.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        NotificationCenter.default.post(name: Self.reopened, object: nil)
        return false
    }
}

private struct MenuIcon: View {
    let listening: Bool
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(systemName: listening ? "waveform.circle.fill" : "waveform")
            .accessibilityLabel("Noi")
            .onReceive(NotificationCenter.default.publisher(for: AppDelegate.reopened)) { _ in show() }
            .task { if UserDefaults.standard.bool(forKey: "showSettings") { show() } } // relaunched from the settings
    }

    private func show() {
        NSApp.activate()
        openSettings()
        Task {
            try? await Task.sleep(for: .milliseconds(200)) // the window exists by then
            // macOS may refuse activation to an app that was just relaunched, leaving the window behind others
            NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.titled) }?.orderFrontRegardless()
        }
    }
}

private struct MenuContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(model.hotKeyFailed ? "Không dùng được \(model.shortcut.label)" : "Giữ \(model.shortcut.label) rồi nói")
        if !model.micAllowed { Button("Cấp quyền Micro…", systemImage: "mic.slash") { model.openPrivacy("Microphone") } }
        if !model.insertAllowed { Button("Cấp quyền chèn chữ…", systemImage: "keyboard") { model.askInsert() } }
        Divider()
        TargetPicker(title: "Dịch sang", model: model)
        if model.packMissing {
            Button("Tải gói dịch…", systemImage: "exclamationmark.triangle") {
                NSApp.activate()
                openWindow(id: "languagePack")
            }
        }
        Button("Sao chép câu vừa nói") { Inserter.copy(model.lastText) }
            .disabled(model.lastText.isEmpty)
        Divider()
        Button("Cài đặt…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Thoát Noi") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
