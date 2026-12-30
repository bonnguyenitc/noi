import Foundation
import TinyASR

/// Streaming recognition in one language. Every call into tinyasr runs on `queue`.
final class Recognizer: @unchecked Sendable {
    private struct Word: Decodable {
        let text: String
        let join: Bool?
    }
    private struct Event: Decodable {
        let type: String
        let words, open, tail: [Word]?
    }

    private let queue = DispatchQueue(label: "noi.recognizer", qos: .userInteractive)
    private var models: OpaquePointer?
    private var language = ""
    private var session: OpaquePointer?
    private var committed: [Word] = []
    private var pending: [Word] = []

    /// Switches to a model and one of its languages. On failure the previous ones stay; returns the reason.
    func load(_ path: String, language: String) async -> String? {
        await withCheckedContinuation { done in
            queue.async {
                guard let vad = Bundle.main.path(forResource: "silero_vad", ofType: "onnx")
                else { return done.resume(returning: String(localized: "Thiếu file model trong app")) }
                var err = [CChar](repeating: 0, count: 512)
                guard let new = tinyasr_load_file(path, vad, &err, err.count) else { return done.resume(returning: String(cString: err)) }
                self.reset()
                tinyasr_free(self.models)
                self.models = new
                self.language = language
                tinyasr_set_threads(new, UInt32(min(4, ProcessInfo.processInfo.activeProcessorCount)))
                done.resume(returning: nil)
            }
        }
    }

    func start() {
        queue.async {
            self.reset()
            self.session = tinyasr_session_new(self.models, self.language, { ProcessInfo.processInfo.systemUptime }, 0, 0, nil, 0)
        }
    }

    func push(_ samples: [Float], onText: @escaping @Sendable (String) -> Void) {
        queue.async {
            guard self.session != nil else { return }
            if self.apply(tinyasr_session_push(self.session, samples, samples.count)) { onText(self.text) }
        }
    }

    func finish() async -> String {
        await withCheckedContinuation { done in
            queue.async {
                self.pending = []
                _ = self.apply(tinyasr_session_finish(self.session))
                var text = self.text
                // the model marks speech cut off mid-sentence with "..."; for dictation that is only noise
                if text.hasSuffix("...") { text.removeLast(3) }
                self.reset()
                done.resume(returning: text)
            }
        }
    }

    func cancel() {
        queue.async { self.reset() }
    }

    private func reset() {
        tinyasr_session_free(session)
        session = nil
        committed = []
        pending = []
    }

    private func apply(_ json: UnsafePointer<CChar>?) -> Bool {
        guard let json, let events = try? JSONDecoder().decode([Event].self, from: Data(String(cString: json).utf8)) else { return false }
        for e in events {
            switch e.type {
            case "commit": committed += e.words ?? []
            case "replace": committed = e.words ?? []
            case "partial": pending = (e.open ?? []) + (e.tail ?? [])
            default: break
            }
        }
        return !events.isEmpty
    }

    private var text: String {
        (committed + pending).reduce(into: "") { s, w in
            if !s.isEmpty, w.join != true { s += " " }
            s += w.text
        }
    }
}
