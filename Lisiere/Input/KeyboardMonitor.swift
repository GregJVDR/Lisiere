import CoreGraphics
import Foundation

enum KeyboardSignal {
    /// Changement d'une touche modificatrice.
    case modifier(keyCode: Int64, flags: UInt64)
    case typing
}

/// Écoute clavier globale. Ne lit que le code des modificateurs ; le contenu des frappes
/// n'est ni lu, ni conservé : seul le fait qu'une touche a été pressée est transmis.
final class KeyboardMonitor {
    private var tap: EventTap?
    private let onSignal: (KeyboardSignal) -> Void

    init(onSignal: @escaping (KeyboardSignal) -> Void) { self.onSignal = onSignal }

    var isRunning: Bool { tap?.isEnabled ?? false }

    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        stop()
        let mask: CGEventMask = 1 << CGEventType.flagsChanged.rawValue | 1 << CGEventType.keyDown.rawValue
        let handler: EventTap.Handler = { [onSignal] type, event in
            guard event.getIntegerValueField(.eventSourceUserData) != lisiereEventTag else { return true }
            if type == .flagsChanged {
                onSignal(.modifier(keyCode: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags.rawValue))
            } else if type == .keyDown {
                onSignal(.typing)
            }
            return true
        }
        // L'écoute passive ne peut pas ralentir la frappe. À défaut, un tap actif qui laisse tout
        // passer fonctionne avec la seule permission Accessibilité.
        tap = EventTap(location: .cgSessionEventTap, options: .listenOnly, mask: mask, enabled: true, handler: handler)
            ?? EventTap(location: .cgSessionEventTap, options: .defaultTap, mask: mask, enabled: true, handler: handler)
        return isRunning
    }

    func stop() {
        tap?.invalidate()
        tap = nil
    }
}
