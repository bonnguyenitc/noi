import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        TabView {
            Tab("Chung", systemImage: "gearshape") { GeneralSettings(model: model) }
            Tab("Khi đang nghe", systemImage: "waveform") { ListeningSettings() }
        }
    }
}

private struct GeneralSettings: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Form {
            Section("Giọng nói") {
                micPicker
                LabeledContent("Thử micro") {
                    if let level = model.testLevel {
                        ProgressView(value: level).frame(width: 140).accessibilityLabel("Âm lượng")
                        Button("Dừng") { model.stopMicTest() }
                    } else {
                        Button("Bắt đầu") { model.startMicTest() }.disabled(!model.micAllowed)
                    }
                }
                spokenPicker
                downloadStatus
            }
            Section {
                TargetPicker(title: "Dịch sang", model: model)
                if model.packMissing {
                    LabeledContent {
                        Button("Tải gói dịch…") { openWindow(id: "languagePack") }
                    } label: {
                        Label("Chưa có gói dịch này trên máy", systemImage: "exclamationmark.triangle")
                    }
                }
            } header: {
                Text("Chữ chèn vào")
            } footer: {
                if let dropped = model.droppedTarget {
                    Text("\(model.spoken.name) không dịch được sang \(languageName(dropped)), nên đã chuyển về Không dịch.")
                } else if model.targets.isEmpty {
                    Text("macOS không dịch được từ \(model.spoken.name).")
                }
            }
            Section {
                ShortcutRow(model: model)
            } header: {
                Text("Phím tắt")
            } footer: {
                Text("Giữ phím để nói, thả ra để chèn. Nếu app khác cũng dùng tổ hợp này, cả hai có thể cùng chạy.")
            }
            Section {
                permission("Micro", model.micAllowed) { model.openPrivacy("Microphone") }
                permission("Chèn chữ vào app khác", model.insertAllowed) { model.askInsert() }
                if !model.insertAllowed {
                    LabeledContent("Đã cấp mà vẫn báo thiếu?") { Button("Mở lại Noi") { model.relaunch() } } // macOS tells a running app its old answer
                }
            } header: {
                Text("Quyền")
            } footer: {
                if !model.insertAllowed {
                    Text("Trong trang vừa mở, bật Noi. Nếu chưa thấy Noi, bấm + để thêm, rồi chọn Override System Protections. Khi chưa có quyền này, Noi chỉ sao chép chữ để bạn tự dán.")
                }
            }
            Section {
                Picker("Ngôn ngữ giao diện", selection: Binding(get: { model.interfaceLanguage }, set: { model.setInterfaceLanguage($0) })) {
                    Text("Theo hệ thống").tag(String?.none)
                    Divider()
                    Text(verbatim: "English").tag(Optional("en"))
                    Text(verbatim: "简体中文").tag(Optional("zh-Hans"))
                    Text(verbatim: "Tiếng Việt").tag(Optional("vi"))
                }
                Toggle("Mở cùng máy", isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { model.refresh() }
        .onDisappear { model.stopMicTest() }
    }

    private var micPicker: some View {
        Picker("Micro", selection: Binding(get: { model.chosenMic?.id }, set: { id in model.setMic(model.mics.first { $0.id == id }) })) {
            Text("Theo hệ thống").tag(String?.none)
            Divider()
            ForEach(model.mics) { Text($0.name).tag(Optional($0.id)) }
            if model.chosenMicMissing, let mic = model.chosenMic {
                Text("\(mic.name) (chưa cắm)").tag(Optional(mic.id))
            }
        }
    }

    private var spokenPicker: some View {
        Picker("Ngôn ngữ nói", selection: Binding(get: { model.pendingSpoken ?? model.spoken }, set: { model.choose($0) })) {
            let ready = SpokenLanguage.all.filter { ModelStore.path($0.file) != nil }
            Section("Đã có trên máy") { ForEach(ready) { Text($0.name).tag($0) } }
            Section("Tải khi chọn (30–38 MB)") {
                ForEach(SpokenLanguage.all.filter { !ready.contains($0) }) { Text($0.name).tag($0) }
            }
        }
    }

    @ViewBuilder private var downloadStatus: some View {
        if let pending = model.pendingSpoken {
            if model.downloadFailed {
                LabeledContent {
                    Button("Thử lại") { model.choose(pending) }
                    Button("Bỏ qua") { model.cancelDownload() }
                } label: {
                    Label("Chưa tải được: \(pending.name)", systemImage: "exclamationmark.triangle")
                }
            } else {
                LabeledContent("Đang tải: \(pending.name)") {
                    if let download = model.download {
                        ProgressView(download).labelsHidden().frame(width: 140)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Button("Huỷ") { model.cancelDownload() }
                }
            }
        }
    }

    private func permission(_ name: LocalizedStringKey, _ allowed: Bool, open: @escaping () -> Void) -> some View {
        LabeledContent(name) {
            if allowed {
                Label("Đã cấp", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Mở Cài đặt hệ thống…", action: open)
            }
        }
    }
}

/// Used in the settings and in the menu.
struct TargetPicker: View {
    let title: LocalizedStringKey
    let model: AppModel

    var body: some View {
        Picker(title, selection: Binding(get: { model.target }, set: { model.setTarget($0) })) {
            Text("Không dịch").tag(String?.none)
            Divider()
            ForEach(model.targets, id: \.self) { Text(languageName($0)).tag(Optional($0)) }
        }
    }
}

private struct ShortcutRow: View {
    let model: AppModel
    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        LabeledContent {
            if model.shortcut != .standard, monitor == nil {
                Button("Về mặc định", systemImage: "arrow.counterclockwise") { use(.standard) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Về \(Shortcut.standard.label)")
            }
            Button(monitor == nil ? model.shortcut.label : String(localized: "Gõ phím mới…")) { monitor == nil ? record() : stop() }
                .accessibilityLabel("Phím tắt để nói: \(model.shortcut.label)")
                .accessibilityHint("Bấm rồi gõ tổ hợp mới, Esc để thôi")
        } label: {
            Text("Giữ để nói")
            if let problem = problem ?? (model.hotKeyFailed ? String(localized: "macOS không cho dùng phím này.") : nil) {
                Text(problem).foregroundStyle(.red)
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func record() {
        problem = nil
        model.pauseShortcut()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53, event.modifierFlags.isDisjoint(with: [.command, .option, .control]) {
                stop()
            } else {
                switch Shortcut.from(event) {
                case .success(let new): use(new)
                case .failure(let refusal): problem = refusal.reason
                }
            }
            return nil
        }
    }

    private func use(_ new: Shortcut) {
        problem = model.setShortcut(new) ? nil : String(localized: "macOS không cho dùng \(new.label).")
        stop()
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        model.resumeShortcut()
    }
}
