import CoreGraphics
import Foundation
import os

/// Marque les événements émis par l'app, pour ne pas les confondre avec une vraie frappe.
let lisiereEventTag: Int64 = 0x4C_49_53

/// Thread dédié aux CGEventTap : le rendu de l'interface ne retarde jamais une frappe.
final class EventTapThread: Thread {
    private let ready = DispatchSemaphore(value: 0)
    private var loop: CFRunLoop!

    static let shared: EventTapThread = {
        let thread = EventTapThread()
        thread.name = "Lisiere.EventTaps"
        thread.qualityOfService = .userInteractive
        thread.start()
        thread.ready.wait()
        return thread
    }()

    override func main() {
        loop = CFRunLoopGetCurrent()
        // Une source factice garde la boucle en vie quand aucun tap n'est installé.
        var context = CFRunLoopSourceContext()
        CFRunLoopAddSource(loop, CFRunLoopSourceCreate(nil, 0, &context), .commonModes)
        ready.signal()
        while !isCancelled { CFRunLoopRunInMode(.defaultMode, 3600, false) }
    }

    func add(_ source: CFRunLoopSource) { CFRunLoopAddSource(loop, source, .commonModes) }
    func remove(_ source: CFRunLoopSource) { CFRunLoopRemoveSource(loop, source, .commonModes) }
}

/// Enveloppe d'un CGEventTap, réactivé si macOS le coupe pour cause de délai dépassé.
final class EventTap {
    /// Renvoie vrai pour laisser passer l'événement, faux pour l'avaler.
    typealias Handler = (CGEventType, CGEvent) -> Bool

    private let handler: Handler
    private let wantsEnabled = OSAllocatedUnfairLock(initialState: false)
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    init?(location: CGEventTapLocation, options: CGEventTapOptions, mask: CGEventMask, enabled: Bool, handler: @escaping Handler) {
        self.handler = handler
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if tap.wantsEnabled.withLock({ $0 }), let port = tap.port { CGEvent.tapEnable(tap: port, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return tap.handler(type, event) ? Unmanaged.passUnretained(event) : nil
        }
        guard let port = CGEvent.tapCreate(
            tap: location, place: .headInsertEventTap, options: options, eventsOfInterest: mask,
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return nil }
        self.port = port
        CGEvent.tapEnable(tap: port, enable: false)
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)!
        self.source = source
        EventTapThread.shared.add(source)
        setEnabled(enabled)
    }

    func setEnabled(_ enabled: Bool) {
        wantsEnabled.withLock { $0 = enabled }
        if let port { CGEvent.tapEnable(tap: port, enable: enabled) }
    }

    var isEnabled: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func invalidate() {
        setEnabled(false)
        if let source { EventTapThread.shared.remove(source) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
    }
}
