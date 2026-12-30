import SwiftUI
import Translation

enum Translator {
    static func status(from source: String, to target: String) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: .init(identifier: source), to: .init(identifier: target))
    }

    /// The languages `source` can be translated into, one per language and script, by name.
    static func targets(from source: String) async -> [String] {
        let availability = LanguageAvailability()
        // regions dropped ("en", not "en-AU"); only Chinese comes in two scripts
        func plain(_ l: Locale.Language) -> String {
            let code = l.languageCode?.identifier ?? ""
            return code == "zh" ? "zh-\(l.script?.identifier ?? "Hans")" : code
        }
        var found: [String] = []
        for id in Set(await availability.supportedLanguages.map(plain)) where id != plain(.init(identifier: source)) {
            if await status(from: source, to: id) != .unsupported { found.append(id) }
        }
        return found.sorted { languageName($0).localizedStandardCompare(languageName($1)) == .orderedAscending }
    }

    static func translate(_ text: String, from source: String, to target: String) async throws -> String {
        try await TranslationSession(installedSource: .init(identifier: source), target: .init(identifier: target)).translate(text).targetText
    }
}

/// Only a SwiftUI view may ask the system to download a language, so the download gets a small window.
struct LanguagePackView: View {
    let model: AppModel
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var request: TranslationSession.Configuration?
    @State private var failed = false

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "translate")
                .font(.largeTitle)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Cần gói dịch \(model.spoken.name) – \(languageName(model.target ?? ""))").multilineTextAlignment(.center).font(.headline)
            Text(failed ? "Chưa tải được. Kiểm tra mạng rồi thử lại." : "macOS tải gói này một lần. Sau đó việc dịch chạy ngay trên máy.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Tải xuống") {
                failed = false
                guard let target = model.target else { return dismissWindow(id: "languagePack") }
                var new = TranslationSession.Configuration(source: .init(identifier: model.spoken.locale), target: .init(identifier: target))
                if new == request { new.invalidate() } // asks again
                request = new
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
        .padding(24)
        .frame(width: 320)
        .translationTask(request) { session in
            do {
                try await session.prepareTranslation()
                await model.checkPack()
                if !model.packMissing { dismissWindow(id: "languagePack") }
            } catch {
                failed = true
            }
        }
    }
}
