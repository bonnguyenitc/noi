import Foundation

/// A language tinyasr can hear: the code its model uses, the model file, and the standard code for names and translation.
struct SpokenLanguage: Hashable, Identifiable {
    let code: String
    let file: String
    let locale: String
    var id: String { code }
    var name: String { languageName(locale) }

    static let vietnamese = all.first { $0.code == "vi" }!

    /// Every language in tinyasr's models, "model code=standard code" where they differ. Spellings of one language kept
    /// only where the script differs; Arabic dialects and kana-only Japanese are left out.
    static let all: [SpokenLanguage] = [
        "vi": "vi", "en-ru-uk": "en ru uk", "en-es-it-pt": "es it pt", "uz": "uz-Latn uz-Cyrl", "fa": "fa", "en-km": "km",
        "ar": "ar", "id-ms": "id ms", "fr-de": "fr de", "zh": "zh-Hans zh-Hant", "tr-az": "tr az", "hi-mr-ur": "hi mr ur",
        "pl-cs-sk": "pl cs sk", "bg-sr-hr-bs-sl-mk": "bg sr=sr-Cyrl sr_latn=sr-Latn hr bs sl mk", "ko": "ko",
        "nl-sv-no-da-is-af": "nl sv no-Bokmål=nb no-Nynorsk=nn da is af", "ja": "ja", "he": "he", "kk-ky": "kk ky",
        "th-lo": "th lo", "my": "my", "gu-bn-pa-si-or-as": "gu pa si or as", "ta-te-kn-ml": "ta te kn ml",
        "hu-fi-et": "hu fi et", "ro-sq": "ro sq", "el": "el", "ka-hy": "ka hy", "yue": "yue", "lt-lv": "lt lv",
        "ku": "ku-Kurmanji=kmr ku-Sorani=ckb", "tt-ba": "tt ba", "mn": "mn", "tg": "tg", "tk": "tk", "am": "am",
        "be": "be", "bn": "bn",
    ].flatMap { file, codes in
        codes.split(separator: " ").map { entry in
            let parts = entry.split(separator: "=").map(String.init)
            return SpokenLanguage(code: parts[0], file: file, locale: parts.last!)
        }
    }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
}

func languageName(_ identifier: String) -> String {
    // the interface language, not the region's
    let name = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "vi").localizedString(forIdentifier: identifier) ?? identifier
    return name.prefix(1).uppercased() + name.dropFirst()
}

/// Recognition models: Vietnamese ships in the app, the others are downloaded when first chosen.
enum ModelStore {
    /// Pinned, so a file always matches the library in Vendor/tinyasr.
    private static let source = URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/c2e03f26442ab2e4b9e14c3919a85eede2f86d84/models/")!
    private static let folder = URL.applicationSupportDirectory.appending(path: "Noi/Models")

    static func path(_ file: String) -> String? {
        if let bundled = Bundle.main.path(forResource: file, ofType: "tzf") { return bundled }
        let url = folder.appending(path: "\(file).tzf")
        return FileManager.default.fileExists(atPath: url.path) ? url.path : nil
    }

    static func remove(_ file: String) {
        try? FileManager.default.removeItem(at: folder.appending(path: "\(file).tzf"))
    }

    /// Cancelling the progress cancels the download.
    @MainActor
    static func download(_ file: String, started: (Progress) -> Void) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let task = URLSession.shared.downloadTask(with: source.appending(path: "\(file).tzf.gz")) { archive, response, error in
                done.resume(with: Result {
                    guard let archive, (response as? HTTPURLResponse)?.statusCode == 200 else { throw error ?? URLError(.badServerResponse) }
                    try unpack(archive, to: folder.appending(path: "\(file).tzf"))
                })
            }
            started(task.progress)
            task.resume()
        }
    }

    /// The file appears under its final name only when complete (gunzip checks the archive's checksum).
    private static func unpack(_ archive: URL, to final: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let partial = folder.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: partial) }
        files.createFile(atPath: partial.path, contents: nil)
        let gunzip = Process()
        gunzip.executableURL = URL(filePath: "/usr/bin/gunzip")
        gunzip.arguments = ["-c"]
        gunzip.standardInput = try FileHandle(forReadingFrom: archive)
        gunzip.standardOutput = try FileHandle(forWritingTo: partial)
        try gunzip.run()
        gunzip.waitUntilExit()
        guard gunzip.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
        _ = try? files.removeItem(at: final)
        try files.moveItem(at: partial, to: final)
    }
}
