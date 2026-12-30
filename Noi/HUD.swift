import SwiftUI

/// The floating capsule. Its panel never takes focus, so the text field being dictated into keeps it.
@MainActor
final class HUD {
    private let panel: NSPanel
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        panel = NSPanel(contentRect: .init(x: 0, y: 0, width: 600, height: 110), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: HUDView(model: model))
    }

    func show() {
        if let screen = NSScreen.main?.visibleFrame { // the screen being typed on
            panel.setFrameOrigin(.init(x: screen.midX - panel.frame.width / 2, y: screen.minY + 16))
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        Task {
            try? await Task.sleep(for: .milliseconds(400)) // let the capsule leave
            if model.phase == .idle { panel.orderOut(nil) }
        }
    }
}

struct HUDView: View {
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let style = ListeningStyle()

    var body: some View {
        ZStack {
            if model.phase != .idle {
                HStack(spacing: 12) { content }
                    .listeningCapsule(glow: model.phase == .listening && style.effect == .glow ? style.colors : nil, level: model.levels.last ?? 0)
                    .frame(maxWidth: 560)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)).combined(with: .offset(y: 12)))
                    .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.15), value: model.phase)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: model.text)
    }

    private var placeholder: String {
        if !model.micReady { return String(localized: "Đang mở micro…") }
        return model.chosenMicMissing ? String(localized: "Đang nghe bằng micro hệ thống…") : String(localized: "Đang nghe…")
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle:
            EmptyView()
        case .listening, .finishing:
            if model.phase == .finishing {
                ProgressView().controlSize(.small).frame(width: 40)
            } else {
                ListeningIndicator(levels: model.levels, effect: style.effect, colors: style.colors)
            }
            Text(model.text.isEmpty ? placeholder : model.text)
                .foregroundStyle(model.text.isEmpty ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.head) // the newest words stay in view
        case .message(let message, let symbol):
            Image(systemName: symbol).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(message).lineLimit(2)
        }
    }
}
