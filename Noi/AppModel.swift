import AVFoundation
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case idle, listening, finishing
        case message(String, symbol: String)
    }

    private(set) var phase = Phase.idle
    private(set) var text = ""
    /// Sound is arriving; before that, words would be lost.
    private(set) var micReady = false
    private(set) var levels = [Float](repeating: 0, count: 7)
    private(set) var lastText = ""
    private(set) var micAllowed = true
    private(set) var insertAllowed = true
    private(set) var hotKeyFailed = false
    private(set) var opensAtLogin = false

    private(set) var spoken = SpokenLanguage.vietnamese
    /// Chosen, but its model is still being downloaded or failed to.
    private(set) var pendingSpoken: SpokenLanguage?
    private(set) var download: Progress?
    private(set) var downloadFailed = false
    /// The language to translate into; nil: none.
    private(set) var target = UserDefaults.standard.string(forKey: "target")
    private(set) var targets: [String] = []
    /// The former target, dropped because the spoken language cannot be translated into it.
    private(set) var droppedTarget: String?
    private(set) var packMissing = false
    private(set) var shortcut = Shortcut.standard
    private(set) var mics: [MicDevice] = []
    /// nil: the system's input. Kept while unplugged.
    private(set) var chosenMic: MicDevice?
    private(set) var testLevel: Float?

    @ObservationIgnored private let mic = Mic()
    @ObservationIgnored private let testMic = Mic()
    @ObservationIgnored private let recognizer = Recognizer()
    @ObservationIgnored private var hud: HUD?
    @ObservationIgnored private var talkKey: HotKey?
    @ObservationIgnored private var escapeKey: HotKey?
    @ObservationIgnored private var loadError: String?
    /// Changes with every dictation and cancel; work that began under another value is stale.
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var languageChoice = 0

    init() {
        refresh()
        Task { await launch() }
    }

    private func launch() async {
        hud = HUD(model: self)
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "shortcut"), let saved = try? JSONDecoder().decode(Shortcut.self, from: data) { shortcut = saved }
        listenForShortcut()
        if let id = defaults.string(forKey: "mic") { chosenMic = MicDevice(id: id, name: defaults.string(forKey: "micName") ?? id) }
        mics = MicDevice.connected()
        for change in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            NotificationCenter.default.addObserver(forName: change, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.mics = MicDevice.connected() }
            }
        }
        // the menu is built once, so what it shows is refreshed as it opens
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        let saved = SpokenLanguage.all.first { $0.code == defaults.string(forKey: "spoken") } ?? .vietnamese
        let ready = ModelStore.path(saved.file) == nil ? SpokenLanguage.vietnamese : saved
        spoken = ready
        loadError = await recognizer.load(ModelStore.path(ready.file) ?? "", language: ready.code)
        if ready != saved { choose(saved) } // its model file is gone
        Task { await loadTargets() }
        #if DEBUG
        setvbuf(stdout, nil, _IOLBF, 0)
        print("ready", loadError ?? "")
        if Mic.feedPath != nil { return }
        #endif
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        if !insertAllowed { CGRequestPostEventAccess() }
        refresh()
        while !insertAllowed || !micAllowed { // nothing tells an app that it was granted access
            try? await Task.sleep(for: .seconds(1))
            refresh()
        }
    }

    func refresh() {
        micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        insertAllowed = CGPreflightPostEventAccess()
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Dictation

    private func press() {
        guard phase != .listening, phase != .finishing else { return }
        refresh()
        #if DEBUG
        if Mic.feedPath != nil { micAllowed = true }
        #endif
        if let loadError { return show(String(localized: "Không mở được model: \(loadError)"), "exclamationmark.triangle.fill") }
        guard micAllowed else { return show(String(localized: "Noi chưa được dùng micro. Mở Cài đặt để cấp quyền."), "mic.slash.fill") }

        stopMicTest()
        turn += 1
        let turn = turn
        text = ""
        micReady = false
        levels = levels.map { _ in 0 }
        phase = .listening
        hud?.show()
        escapeKey = HotKey(key: kVK_Escape, onPress: { [weak self] in self?.cancel() })
        recognizer.start()
        mic.start(device: chosenMic?.id) { [weak self, recognizer] samples, level in
            Task { @MainActor in self?.heard(level, turn) }
            recognizer.push(samples) { [weak self] text in
                Task { @MainActor in self?.recognized(text, turn) }
            }
        } onFailure: { [weak self] in
            Task { @MainActor in
                guard let self, self.turn == turn else { return }
                self.cancel()
                self.show(String(localized: "Không mở được micro"), "mic.slash.fill")
            }
        }
    }

    private func heard(_ level: Float, _ turn: Int) {
        guard turn == self.turn, phase == .listening else { return }
        micReady = true
        levels = levels.dropFirst() + [level]
    }

    private func recognized(_ text: String, _ turn: Int) {
        guard turn == self.turn, phase == .listening else { return }
        self.text = text
        #if DEBUG
        print("partial:", text)
        #endif
    }

    private func release() {
        guard phase == .listening else { return }
        phase = .finishing
        let turn = turn
        Task {
            try? await Task.sleep(for: .milliseconds(150)) // the last syllable often outlives the key
            await mic.stop()
            guard turn == self.turn else { return }
            await deliver(await recognizer.finish(), turn)
        }
    }

    private func deliver(_ spoken: String, _ turn: Int) async {
        guard turn == self.turn else { return }
        guard !spoken.isEmpty else { return end() }
        lastText = spoken
        var result = spoken
        var note: String?
        if let target {
            do {
                result = try await Translator.translate(spoken, from: self.spoken.locale, to: target)
            } catch {
                note = String(localized: "Chưa dịch được nên giữ câu gốc. Mở Cài đặt để tải gói dịch.")
            }
            guard turn == self.turn else { return }
            lastText = result
        }
        text = result
        let outcome = await Inserter.insert(result)
        #if DEBUG
        print("final:", result, "|", outcome, "|", note ?? "-")
        #endif
        guard turn == self.turn else { return }
        end()
        switch outcome {
        case .needsPermission: show(String(localized: "Đã sao chép. Bấm ⌘V để dán."), "doc.on.clipboard.fill")
        case .secureField: show(String(localized: "Không chèn vào ô mật khẩu"), "lock.fill")
        case .inserted: if let note { show(note, "translate") }
        }
    }

    private func cancel() {
        turn += 1
        recognizer.cancel()
        Task { await mic.stop() }
        end()
    }

    private func end() {
        escapeKey?.unregister()
        escapeKey = nil
        phase = .idle
        hud?.hide()
    }

    private func show(_ message: String, _ symbol: String) {
        turn += 1
        let turn = turn
        phase = .message(message, symbol: symbol)
        hud?.show()
        AccessibilityNotification.Announcement(message).post()
        Task {
            try? await Task.sleep(for: .seconds(3))
            if turn == self.turn { end() }
        }
    }

    // MARK: Languages

    /// Dictation keeps its current language until the new model is ready.
    func choose(_ language: SpokenLanguage) {
        languageChoice += 1
        let choice = languageChoice
        download?.cancel()
        download = nil
        downloadFailed = false
        pendingSpoken = language == spoken ? nil : language
        guard pendingSpoken != nil else { return }
        Task {
            do {
                if ModelStore.path(language.file) == nil {
                    try await ModelStore.download(language.file) { download = $0 }
                }
                guard choice == languageChoice else { return }
                if phase == .listening || phase == .finishing { cancel() }
                if let error = await recognizer.load(ModelStore.path(language.file) ?? "", language: language.code) {
                    ModelStore.remove(language.file)
                    throw NSError(domain: error, code: 0)
                }
                guard choice == languageChoice else { return }
                loadError = nil
                spoken = language
                UserDefaults.standard.set(language.code, forKey: "spoken")
                pendingSpoken = nil
                download = nil
                await loadTargets()
            } catch {
                guard choice == languageChoice else { return }
                download = nil
                downloadFailed = true
            }
        }
    }

    func cancelDownload() { choose(spoken) }

    func setTarget(_ new: String?) {
        droppedTarget = nil
        target = new
        UserDefaults.standard.set(new, forKey: "target")
        Task { await checkPack() }
    }

    private func loadTargets() async {
        let source = spoken
        let found = await Translator.targets(from: source.locale)
        guard source == spoken, !found.isEmpty || source != .vietnamese else { return } // empty for Vietnamese: the service failed
        targets = found
        if let target, !found.contains(target) {
            setTarget(nil)
            droppedTarget = target
        }
        await checkPack()
    }

    func checkPack() async {
        guard let target else { return packMissing = false }
        let status = await Translator.status(from: spoken.locale, to: target)
        if target == self.target { packMissing = status != .installed }
    }

    // MARK: Shortcut

    private func listenForShortcut() {
        talkKey?.unregister()
        talkKey = HotKey(key: shortcut.key, modifiers: shortcut.modifiers, onPress: { [weak self] in self?.press() }, onRelease: { [weak self] in self?.release() })
        hotKeyFailed = talkKey == nil
    }

    /// While a new shortcut is typed, the current one must reach the recorder.
    func pauseShortcut() {
        talkKey?.unregister()
        talkKey = nil
    }

    func resumeShortcut() {
        if talkKey == nil { listenForShortcut() }
    }

    /// False if macOS refuses the keys; the former shortcut then stays.
    func setShortcut(_ new: Shortcut) -> Bool {
        let old = shortcut
        shortcut = new
        listenForShortcut()
        guard !hotKeyFailed else {
            shortcut = old
            listenForShortcut()
            return false
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "shortcut")
        return true
    }

    // MARK: Microphone

    var chosenMicMissing: Bool { chosenMic.map { chosen in !mics.contains { $0.id == chosen.id } } ?? false }

    func setMic(_ mic: MicDevice?) {
        chosenMic = mic
        UserDefaults.standard.set(mic?.id, forKey: "mic")
        UserDefaults.standard.set(mic?.name, forKey: "micName")
        if testLevel != nil { startMicTest() }
    }

    func startMicTest() {
        testLevel = 0
        testMic.start(device: chosenMic?.id) { [weak self] _, level in
            Task { @MainActor in if self?.testLevel != nil { self?.testLevel = level } }
        } onFailure: { [weak self] in
            Task { @MainActor in self?.testLevel = nil }
        }
    }

    func stopMicTest() {
        guard testLevel != nil else { return }
        testLevel = nil
        Task { await testMic.stop() }
    }

    // MARK: System

    func askInsert() {
        CGRequestPostEventAccess() // offers Noi in that page's + menu; its prompt does not come back after a refusal
        openPrivacy("Accessibility")
    }

    /// Opens a page under Privacy & Security.
    func openPrivacy(_ list: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(list)")!)
    }

    /// The interface language; nil: the system's. Takes effect when Noi starts.
    var interfaceLanguage: String? {
        let saved = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier!)?["AppleLanguages"] as? [String]
        return ["en", "zh-Hans", "vi"].first { saved?.first?.hasPrefix($0) == true } // System Settings may store "en-VN"
    }

    func setInterfaceLanguage(_ language: String?) {
        guard language != interfaceLanguage else { return }
        if let language { UserDefaults.standard.set([language], forKey: "AppleLanguages") } else { UserDefaults.standard.removeObject(forKey: "AppleLanguages") }
        relaunch()
    }

    func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = ["-showSettings", "YES"]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, _ in
            guard app != nil else { return }
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            show(String(localized: "Không đổi được mục mở cùng máy"), "exclamationmark.triangle.fill")
        }
        refresh()
    }
}
