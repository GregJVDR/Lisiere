import SwiftUI

enum HUDStyle {
    static let accent = Color(red: 0.38, green: 0.47, blue: 0.95)
    static let background = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let surface = Color(red: 0.19, green: 0.19, blue: 0.21)
    static let surfaceActive = Color(red: 0.30, green: 0.30, blue: 0.33)
    static let padWidth: CGFloat = 400
}

/// Représentation miniature du trackpad et de ses zones.
struct PadView: View {
    let state: HUDState
    var width = HUDStyle.padWidth

    private var height: CGFloat { width / state.aspect }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(state.layout.zones, id: \.self) { zone in
                let frame = frame(of: zone)
                content(of: zone, size: frame.size)
                    .frame(width: frame.width, height: frame.height)
                    .background(background(of: zone, size: frame.size))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .offset(x: frame.minX, y: frame.minY)
            }
            strokePath
            ForEach(Array(state.fingers.enumerated()), id: \.offset) { _, finger in
                Circle()
                    .fill(.white.opacity(0.9))
                    .overlay(Circle().stroke(.white.opacity(0.3), lineWidth: 6))
                    .frame(width: 18, height: 18)
                    .position(point(finger))
            }
        }
        .frame(width: width, height: height)
        .padding(7)
        .background(HUDStyle.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14)))
    }

    private func point(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * width, y: (1 - point.y) * height) }

    private func frame(of zone: PadZone) -> CGRect {
        let rect = state.layout.rect(for: zone)
        return CGRect(x: rect.minX * width, y: (1 - rect.maxY) * height, width: rect.width * width, height: rect.height * height)
            .insetBy(dx: 2, dy: 2)
    }

    @ViewBuilder
    private func content(of zone: PadZone, size: CGSize) -> some View {
        switch zone {
        case .button(let index):
            let binding = state.buttons.indices.contains(index) ? state.buttons[index] : ActionBinding()
            VStack(spacing: 4) {
                Image(systemName: binding.kind.symbol).font(.system(size: 14, weight: .semibold))
                if size.height > 40 {
                    Text(binding.title).font(.system(size: 10, weight: .medium)).lineLimit(1).padding(.horizontal, 4)
                }
            }
            .foregroundStyle(.white)
        case .slider(let side):
            Image(systemName: (state.sliderRoles[side] ?? .volume).symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
        case .canvas:
            VStack {
                Spacer()
                if let title = state.nowPlaying, state.stroke.isEmpty {
                    Text(title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1).padding(10)
                }
            }
        }
    }

    @ViewBuilder
    private func background(of zone: PadZone, size: CGSize) -> some View {
        switch zone {
        case .button(let index): state.pressedButton == index ? HUDStyle.accent : HUDStyle.surface
        case .slider(let side):
            ZStack(alignment: .bottom) {
                HUDStyle.surface
                (state.activeSlider == side ? HUDStyle.accent : HUDStyle.surfaceActive)
                    .frame(height: size.height * (state.sliderValues[side] ?? 0))
            }
        case .canvas: HUDStyle.surface.opacity(0.75)
        }
    }

    private var strokePath: some View {
        Path { path in
            guard state.stroke.count > 1 else { return }
            path.addLines(state.stroke.map(point))
        }
        .stroke(
            state.strokeSucceeded ? Color.green : HUDStyle.accent,
            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        )
        .frame(width: width, height: height)
    }
}

/// Pastille : valeur d'un curseur, action déclenchée ou avertissement.
struct HUDPill: View {
    let message: HUDState.Message

    var body: some View {
        HStack(spacing: 10) {
            switch message {
            case .value(let role, let value):
                Image(systemName: role == .volume && value <= 0.001 ? "speaker.slash.fill" : role.symbol)
                    .frame(width: 22)
                Capsule().fill(.white.opacity(0.22)).frame(width: 180, height: 5)
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 180 * value, height: 5) }
                Text("\(Int((value * 100).rounded()))")
                    .monospacedDigit().foregroundStyle(.white.opacity(0.7)).frame(width: 32, alignment: .trailing)
            case .action(let symbol, let gesture, let title):
                Image(systemName: symbol).foregroundStyle(gesture == nil ? .white : .green)
                if let gesture {
                    Text(gesture).fontWeight(.semibold)
                    Image(systemName: "arrow.right").foregroundStyle(.white.opacity(0.5))
                }
                Text(title).lineLimit(1)
            case .notice(let text):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                Text(text).lineLimit(1)
            }
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(height: 42)
        .background(HUDStyle.background, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

struct HUDRootView: View {
    @ObservedObject var model: HUDModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            ZStack { if let message = model.state.message { HUDPill(message: message).transition(.opacity) } }
                .frame(height: 42)
            if model.showsPad { PadView(state: model.state).opacity(model.state.isActive ? 1 : 0) }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.state.isActive)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.state.message == nil)
        .scaleEffect(model.scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

final class HUDModel: ObservableObject {
    @Published var state = HUDState()
    @Published var showsPad = true
    @Published var scale: CGFloat = 1
}
