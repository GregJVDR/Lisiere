import CoreGraphics
import Foundation
import os

/// Neutralise pointeur, clics, défilement et gestes système pendant l'activation.
/// Le tap est créé une fois puis seulement activé ou coupé : au repos, son coût est nul.
final class PointerSuppressor {
    private var tap: EventTap?
    private let anchor = OSAllocatedUnfairLock(initialState: CGPoint.zero)
    private var isFrozen = false

    /// Types d'événements avalés. 18-20, 29-32, 34 et 37 sont les gestes de NSEvent.EventType.
    private static let types: [UInt32] = [
        CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        .mouseMoved, .scrollWheel,
    ].map(\.rawValue) + [18, 19, 20, 29, 30, 31, 32, 34, 37]

    var isReady: Bool { tap != nil }

    @discardableResult
    func prepare() -> Bool {
        if tap != nil { return true }
        let mask = Self.types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1)) }
        let handler: EventTap.Handler = { [anchor] type, event in
            switch type {
            case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
                let origin = anchor.withLock { $0 }
                let location = event.location
                if abs(location.x - origin.x) > 0.5 || abs(location.y - origin.y) > 0.5 {
                    CGWarpMouseCursorPosition(origin)
                }
            default: break
            }
            return false
        }
        tap = EventTap(location: .cghidEventTap, options: .defaultTap, mask: mask, enabled: false, handler: handler)
            ?? EventTap(location: .cgSessionEventTap, options: .defaultTap, mask: mask, enabled: false, handler: handler)
        return tap != nil
    }

    func freeze() {
        guard !isFrozen, let tap else { return }
        isFrozen = true
        let position = CGEvent(source: nil)?.location ?? .zero
        anchor.withLock { $0 = position }
        CGAssociateMouseAndMouseCursorPosition(0)
        tap.setEnabled(true)
    }

    func release() {
        guard isFrozen else { return }
        isFrozen = false
        tap?.setEnabled(false)
        // Réassocier annule aussi le délai de 250 ms que CGWarp impose aux mouvements.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    func invalidate() {
        release()
        tap?.invalidate()
        tap = nil
    }
}
