import AppKit
import ApplicationServices

final class PermissionCenter: ObservableObject {
    enum Kind { case accessibility, inputMonitoring }

    @Published private(set) var accessibility = AXIsProcessTrusted()
    @Published private(set) var inputMonitoring = CGPreflightListenEventAccess()
    @Published private(set) var receivesTouches = false
    /// Vrai quand macOS a réellement accepté les écoutes, pas seulement affiché la case cochée.
    @Published private(set) var inputsRunning = false
    @Published private(set) var trackpads: [TrackpadInfo] = []

    /// Démarre ou arrête les écoutes et renvoie leur état.
    var updateInputs: (_ allowed: Bool) -> Bool = { _ in false }
    var onStatusChanged: () -> Void = {}
    var touchProbe: () -> Bool = { false }
    private var timer: Timer?

    func startPolling() {
        // macOS n'envoie aucune notification fiable. Une permission retirée doit aussi être vue
        // vite, car un tap actif sans autorisation peut bloquer les entrées.
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func setTrackpads(_ list: [TrackpadInfo]) { trackpads = list }

    func refresh() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibility {
            accessibility = trusted
            inputsRunning = updateInputs(trusted)
            onStatusChanged()
        } else if trusted, !inputsRunning, updateInputs(true) {
            inputsRunning = true
            onStatusChanged()
        }
        let listening = CGPreflightListenEventAccess()
        if listening != inputMonitoring { inputMonitoring = listening }
        let touches = touchProbe()
        if touches != receivesTouches { receivesTouches = touches }
    }

    /// macOS n'applique parfois une permission qu'au lancement suivant.
    func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, _ in
            if app != nil { DispatchQueue.main.async { NSApp.terminate(nil) } }
        }
    }

    /// Ajoute l'app à la liste système puis ouvre la bonne page : seul l'utilisateur peut cocher.
    func request(_ kind: Kind) {
        let anchor: String
        switch kind {
        case .accessibility:
            _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
            anchor = "Privacy_Accessibility"
        case .inputMonitoring:
            _ = CGRequestListenEventAccess()
            anchor = "Privacy_ListenEvent"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") { NSWorkspace.shared.open(url) }
    }
}
