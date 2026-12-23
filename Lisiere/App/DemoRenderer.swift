#if DEBUG
import AppKit
import SwiftUI

/// `Lisiere --demo <dossier>` : joue un scénario au doigt simulé à travers le vrai
/// GestureEngine et les vraies vues du HUD, puis écrit chaque image (voir scripts/make-demo.sh).
enum DemoRenderer {
    static let framesPerSecond = 40.0
    private static let duration = 9.6
    private static let aspect: CGFloat = 1.625

    @MainActor
    static func run(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var engine = GestureEngine()
        var state = HUDState()
        state.aspect = aspect
        state.sliderValues = [.left: 0.55, .right: 0.3]
        var messageEnd = 0.0

        for index in 0..<Int(duration * framesPerSecond) {
            let time = Double(index) / framesPerSecond
            let finger = finger(at: time)
            state.fingers = finger.map { [$0] } ?? []
            let contacts = state.fingers.map { TouchContact(id: 1, position: $0) }
            for event in engine.process(TouchFrame(timestamp: time, aspect: aspect, contacts: contacts)) {
                let previous = state.messageID
                apply(event, to: &state)
                if state.messageID != previous { messageEnd = time + 1.2 }
            }
            if time > 8.0 { state.stroke = [] }

            let view = DemoView(
                state: state, keyDown: time > 0.5 && time < 8.2,
                padOpacity: ramp(time, 0.62, 0.8) * (1 - ramp(time, 8.2, 8.4)),
                pillOpacity: 1 - ramp(time, messageEnd, messageEnd + 0.18)
            )
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage else { continue }
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            try? data?.write(to: directory.appendingPathComponent(String(format: "%04d.png", index)))
        }
    }

    private static func apply(_ event: GestureEvent, to state: inout HUDState) {
        switch event {
        case .sliderBegan(let side): state.activeSlider = side
        case .sliderMoved(let side, let delta, _):
            let value = min(max((state.sliderValues[side] ?? 0) + Double(delta), 0), 1)
            state.sliderValues[side] = value
            state.show(.value(state.sliderRoles[side] ?? .volume, value))
        case .sliderEnded: state.activeSlider = nil
        case .buttonDown(let index): state.pressedButton = index
        case .buttonCancelled: state.pressedButton = nil
        case .buttonPressed(let index):
            state.pressedButton = nil
            state.show(.action(symbol: state.buttons[index].kind.symbol, gesture: nil, title: state.buttons[index].title))
        case .strokeChanged(let points): state.stroke = points
        case .shape(let shape):
            state.strokeSucceeded = true
            state.show(.action(symbol: "checkmark.circle.fill", gesture: shape.label, title: AppSettings().action(for: shape).title))
        case .strokeUnknown: state.stroke = []
        }
    }

    private static func ramp(_ time: Double, _ start: Double, _ end: Double) -> Double {
        let t = min(max((time - start) / (end - start), 0), 1)
        return t * t * (3 - 2 * t)
    }

    private static func finger(at time: Double) -> CGPoint? {
        switch time {
        case 1.1..<3.0:
            return CGPoint(x: 0.945, y: 0.2 + 0.42 * ramp(time, 1.25, 2.1) - 0.14 * ramp(time, 2.2, 2.85))
        case 3.4..<4.9:
            return CGPoint(x: 0.055, y: 0.5 - 0.3 * ramp(time, 3.5, 4.1) + 0.42 * ramp(time, 4.15, 4.8))
        case 5.3..<5.5: return CGPoint(x: 0.5, y: 0.89)
        case 6.1..<7.4:
            let angle = Double.pi / 2 - 2.04 * .pi * ramp(time, 6.15, 7.35)
            return CGPoint(x: 0.5 + 0.25 * cos(angle) / aspect, y: 0.39 + 0.25 * sin(angle))
        default: return nil
        }
    }
}

private struct DemoView: View {
    let state: HUDState
    let keyDown: Bool
    let padOpacity: Double
    let pillOpacity: Double

    var body: some View {
        VStack(spacing: 14) {
            ZStack { if let message = state.message { HUDPill(message: message).opacity(pillOpacity) } }.frame(height: 42)
            PadView(state: state).opacity(padOpacity)
            VStack(alignment: .leading, spacing: 8) {
                Text("⌥").font(.system(size: 17))
                Text("option").font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(width: 92, height: 62, alignment: .leading)
            .background(keyDown ? HUDStyle.accent : HUDStyle.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.16)))
            .scaleEffect(keyDown ? 0.95 : 1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 60)
        }
        .frame(width: 600, height: 440)
        .background(LinearGradient(
            colors: [Color(red: 0.15, green: 0.16, blue: 0.36), Color(red: 0.38, green: 0.32, blue: 0.62), Color(red: 0.80, green: 0.55, blue: 0.62)],
            startPoint: .top, endPoint: .bottom
        ))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
#endif
