#if DEBUG
import AppKit
import SwiftUI

/// `Lisiere --render <dossier>` : rend l'interface en PNG sans rien afficher ni demander.
enum PreviewRenderer {
    static func run(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = SettingsStore(defaults: UserDefaults(suiteName: "local.lisiere.preview")!)
        let permissions = PermissionCenter()

        var volume = HUDState()
        volume.isActive = true
        volume.sliderValues = [.left: 0.8, .right: 0.47]
        volume.activeSlider = .right
        volume.fingers = [CGPoint(x: 0.95, y: 0.37)]
        volume.nowPlaying = "Titre · Artiste"
        volume.show(.value(.volume, 0.47))
        render(hud(volume), size: NSSize(width: 480, height: 360), to: directory, "hud-volume")

        var circle = HUDState()
        circle.isActive = true
        circle.sliderValues = [.left: 0.8, .right: 0.3]
        circle.stroke = (0...60).map { step in
            let angle = Double(step) / 60 * 2 * .pi
            return CGPoint(x: 0.5 + 0.16 * cos(angle), y: 0.39 + 0.256 * sin(angle))
        }
        circle.strokeSucceeded = true
        circle.show(.action(symbol: "checkmark.circle.fill", gesture: "Cercle", title: "Mission Control"))
        render(hud(circle), size: NSSize(width: 480, height: 360), to: directory, "hud-cercle")

        render(OnboardingView(permissions: permissions, store: store) {}, size: NSSize(width: 540, height: 620), to: directory, "assistant")
        render(SettingsView(store: store, permissions: permissions), size: NSSize(width: 580, height: 540), to: directory, "reglages")
    }

    private static func hud(_ state: HUDState) -> some View {
        let model = HUDModel()
        model.state = state
        return HUDRootView(model: model).background(LinearGradient(colors: [.indigo, .pink.opacity(0.6)], startPoint: .top, endPoint: .bottom))
    }

    private static func render(_ view: some View, size: NSSize, to directory: URL, _ name: String) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.setContentSize(size)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("\(name).png"))
    }
}
#endif
