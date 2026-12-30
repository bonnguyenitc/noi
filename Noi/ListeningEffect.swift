import SwiftUI

enum ListeningEffect: String, CaseIterable, Identifiable {
    case bars, wave, glow, orb

    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .bars: "Cột sóng"
        case .wave: "Sóng Siri"
        case .glow: "Viền phát sáng"
        case .orb: "Quả cầu"
        }
    }
}

enum ListeningColor: String, CaseIterable, Identifiable {
    case system, blue, purple, pink, orange, multicolor, custom

    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .system: "Theo hệ thống"
        case .blue: "Xanh dương"
        case .purple: "Tím"
        case .pink: "Hồng"
        case .orange: "Cam"
        case .multicolor: "Nhiều màu"
        case .custom: "Tuỳ chọn"
        }
    }
}

/// The look chosen in the settings; views holding it redraw when it changes.
struct ListeningStyle: DynamicProperty {
    @AppStorage("listeningEffect") var effect = ListeningEffect.bars
    @AppStorage("listeningColor") var color = ListeningColor.system
    @AppStorage("listeningCustomColor") private var customHex = "00C7BE"

    var custom: Color {
        get { Color(hex: customHex) ?? .teal }
        nonmutating set { if let hex = newValue.hex { customHex = hex } }
    }

    /// Always three, so every effect can layer them.
    var colors: [Color] {
        switch color {
        case .system: Self.shades(.accentColor)
        case .blue: Self.shades(.blue)
        case .purple: Self.shades(.purple)
        case .pink: Self.shades(.pink)
        case .orange: Self.shades(.orange)
        case .multicolor: [.blue, .pink, .orange]
        case .custom: Self.shades(custom)
        }
    }

    private static func shades(_ color: Color) -> [Color] {
        [color, color.mix(with: .white, by: 0.4), color.mix(with: .black, by: 0.2)]
    }
}

extension Color {
    init?(hex: String) {
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    var hex: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let parts = [c.redComponent, c.greenComponent, c.blueComponent].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", parts[0], parts[1], parts[2])
    }
}

/// What moves beside the words.
struct ListeningIndicator: View {
    let levels: [Float]
    let effect: ListeningEffect
    let colors: [Color]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Image(systemName: "mic.fill").foregroundStyle(colors[0]).frame(width: 40, height: 24)
            } else {
                switch effect {
                case .bars, .glow: Bars(levels: levels, colors: colors)
                case .wave: Animated(level: levels.last ?? 0) { SiriWave(level: $0, time: $1, colors: colors) }.frame(width: 84, height: 40)
                case .orb: Animated(level: levels.last ?? 0) { Orb(level: $0, time: $1, colors: colors) }.frame(width: 40, height: 40)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// The capsule around the words, in the HUD and in the settings' preview. `glow`: the colors of its lit edge.
    func listeningCapsule(glow: [Color]?, level: Float) -> some View { modifier(ListeningCapsule(glow: glow, level: level)) }
}

private struct ListeningCapsule: ViewModifier {
    let glow: [Color]?
    let level: Float
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .font(.title3)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            // plain glass is unreadable over a page of the opposite brightness
            .background((colorScheme == .dark ? Color.black : .white).opacity(0.6), in: .capsule)
            .glassEffect(.regular, in: .capsule)
            .background {
                if let glow, !reduceMotion {
                    Animated(level: level) { GlowEdge(level: $0, time: $1, colors: glow) }.accessibilityHidden(true)
                }
            }
    }
}

/// Redraws with the time, and glides between the microphone's 20 or so levels a second.
private struct Animated<Content: View>: View {
    let level: Float
    @ViewBuilder let content: (_ level: Double, _ time: Double) -> Content

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            Gliding(level: Double(level), time: timeline.date.timeIntervalSinceReferenceDate, content: content)
                .animation(.smooth(duration: 0.18), value: level)
        }
    }
}

private struct Gliding<Content: View>: View, Animatable {
    var level: Double
    let time: Double
    let content: (Double, Double) -> Content

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View { content(level, time) }
}

private struct Bars: View {
    let levels: [Float]
    let colors: [Color]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { i in
                Capsule().frame(width: 3, height: 4 + 20 * CGFloat(levels[i] * levels[i]))
            }
        }
        .animation(.smooth(duration: 0.1), value: levels)
        .frame(width: 40, height: 24)
        .foregroundStyle(.linearGradient(colors: [colors[0], colors[1]], startPoint: .leading, endPoint: .trailing))
    }
}

/// Adapted from siriwave's iOS 9 curve (MIT, see ThirdPartyNotices.txt); sines of the time replace its random humps.
struct SiriWave: View {
    let level: Double
    let time: Double
    let colors: [Color]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let middle = size.height / 2
            context.fill(
                Path(CGRect(x: 0, y: middle - 0.5, width: size.width, height: 1)),
                with: .linearGradient(Gradient(colors: [.clear, colors[0], .clear]), startPoint: .zero, endPoint: .init(x: size.width, y: 0))
            )
            context.blendMode = colorScheme == .dark ? .plusLighter : .normal
            for (layer, color) in colors.enumerated() {
                let steps = stride(from: 0, through: 1, by: 0.02)
                let heights = steps.map { Self.height(at: $0 * 2 - 1, layer: layer, level: level, time: time) * (middle - 1) }
                var path = Path()
                path.addLines(zip(steps, heights).map { .init(x: $0 * size.width, y: middle - $1) }
                    + zip(steps, heights).reversed().map { .init(x: $0 * size.width, y: middle + $1) })
                context.fill(path, with: .color(color.opacity(0.7)))
            }
        }
    }

    /// 0...1, for `x` in -1...1.
    static func height(at x: Double, layer: Int, level: Double, time: Double) -> Double {
        let seed = Double(layer) * 2.1
        let humps = (0..<3).reduce(0.0) { sum, i in
            let n = Double(i)
            let near = x * 6 - (n - 1) * 3 - 2 * sin(time * 0.7 + seed + n * 1.7)
            let swell = 0.65 + 0.35 * sin(time * (1.3 + n * 0.4) + seed * 2 + n)
            return max(sum, swell * abs(sin(near * 0.8 - time * (3 + n) - seed)) * attenuation(near))
        }
        return tanh(humps * attenuation(x * 2) * (0.12 + 2.8 * level)) // rounds loud peaks off instead of cutting them
    }

    private static func attenuation(_ x: Double) -> Double { pow(4 / (4 + x * x), 4) }
}

/// Adapted from IntelligenceGlow (MIT, see ThirdPartyNotices.txt); the voice drives how far the light reaches.
struct GlowEdge: View {
    let level: Double
    let time: Double
    let colors: [Color]

    var body: some View {
        let gradient = AngularGradient(colors: colors + [colors[0]], center: .center, angle: .radians((time * 1.6).truncatingRemainder(dividingBy: 2 * .pi)))
        ZStack {
            Capsule().stroke(gradient, lineWidth: 3)
            Capsule().stroke(gradient, lineWidth: 5 + 5 * level).blur(radius: 4)
            Capsule().stroke(gradient, lineWidth: 6 + 14 * level).blur(radius: 10).opacity(0.4 + 0.6 * level)
        }
    }
}

struct Orb: View {
    let level: Double
    let time: Double
    let colors: [Color]

    var body: some View {
        let drift = { (seed: Double) in Float(0.5 + 0.3 * sin(time * 1.4 + seed)) }
        MeshGradient(
            width: 3, height: 3,
            points: [[0, 0], [drift(0), 0], [1, 0], [0, drift(2)], [drift(4), drift(1)], [1, drift(3)], [0, 1], [drift(5), 1], [1, 1]],
            colors: [colors[1], colors[0], colors[2], colors[0], colors[1], colors[0], colors[2], colors[0], colors[1]]
        )
        .overlay(RadialGradient(colors: [.white.opacity(0.75), .clear], center: .init(x: 0.35, y: 0.28), startRadius: 0, endRadius: 14))
        .clipShape(.circle)
        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
        .shadow(color: colors[0].opacity(0.3 + 0.6 * level), radius: 2 + 6 * level)
        .scaleEffect(0.62 + 0.38 * min(level * 1.3, 1))
    }
}

/// The settings' tab. The preview's voice is made up, so the microphone stays off.
struct ListeningSettings: View {
    private let style = ListeningStyle()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Form {
            TimelineView(.animation(minimumInterval: 0.05, paused: reduceMotion)) { timeline in
                let levels = Self.levels(timeline.date.timeIntervalSinceReferenceDate)
                HStack(spacing: 12) {
                    ListeningIndicator(levels: levels, effect: style.effect, colors: style.colors)
                    Text("Đang nghe…").foregroundStyle(.secondary)
                }
                .listeningCapsule(glow: style.effect == .glow ? style.colors : nil, level: levels[6])
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .accessibilityHidden(true)
            Picker("Hiệu ứng", selection: style.$effect) {
                ForEach(ListeningEffect.allCases) { Text($0.name).tag($0) }
            }
            Picker("Màu", selection: style.$color) {
                ForEach(ListeningColor.allCases) { Text($0.name).tag($0) }
            }
            if style.color == .custom {
                ColorPicker("Màu tuỳ chọn", selection: Binding(get: { style.custom }, set: { style.custom = $0 }), supportsOpacity: false)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static func levels(_ time: Double) -> [Float] {
        (0..<7).map { i in
            let t = time - Double(6 - i) * 0.05
            return Float(max(0, 0.45 + 0.25 * sin(t * 2.3) + 0.25 * sin(t * 11) * sin(t * 1.7)))
        }
    }
}
