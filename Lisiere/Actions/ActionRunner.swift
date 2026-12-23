import AppKit
import os

/// Exécute les actions associées aux boutons et aux tracés. À appeler sur le thread principal.
enum ActionRunner {
    private static let log = Logger(subsystem: "local.lisiere.app", category: "actions")
    private typealias DockNotification = @convention(c) (CFString, Int32) -> Void
    private static let sendToDock: DockNotification? = DynamicLibrary(
        "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
    ).symbol("CoreDockSendNotification").map { unsafeBitCast($0, to: DockNotification.self) }

    static func run(_ binding: ActionBinding) {
        switch binding.kind {
        case .none: break
        case .missionControl: dock("com.apple.expose.awake", fallback: [])
        case .appExpose: dock("com.apple.expose.front.awake", fallback: ["2"])
        case .showDesktop: dock("com.apple.showdesktop.awake", fallback: ["1"])
        case .mediaPrevious: MediaController.press(.previous)
        case .mediaPlayPause: MediaController.press(.playPause)
        case .mediaNext: MediaController.press(.next)
        case .toggleMute: if let muted = VolumeController.isMuted { VolumeController.setMuted(!muted) }
        case .openApp: open(binding.argument)
        case .runShortcut: runShortcut(binding.argument)
        case .keystroke: press(binding)
        }
    }

    /// CoreDockSendNotification est privé ; Mission Control.app rend le même service, plus lentement.
    private static func dock(_ name: String, fallback arguments: [String]) {
        if let sendToDock {
            sendToDock(name as CFString, 0)
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: "/System/Applications/Mission Control.app"), configuration: configuration
        )
    }

    private static func open(_ path: String) {
        guard !path.isEmpty else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init()) { _, error in
            if let error { log.error("Ouverture impossible : \(error.localizedDescription)") }
        }
    }

    private static func runShortcut(_ name: String) {
        guard !name.isEmpty else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name]
        do { try process.run() } catch { log.error("Raccourci impossible : \(error.localizedDescription)") }
    }

    private static func press(_ binding: ActionBinding) {
        guard !binding.keyLabel.isEmpty else { return }
        let source = CGEventSource(stateID: .privateState) // ignore Option si elle est encore enfoncée
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: binding.keyCode, keyDown: isDown) else { continue }
            event.flags = CGEventFlags(rawValue: binding.modifiers)
            event.setIntegerValueField(.eventSourceUserData, value: lisiereEventTag)
            event.post(tap: .cgSessionEventTap)
        }
    }
}
