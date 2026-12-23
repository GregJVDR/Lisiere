import Foundation
import IOKit
import os

struct TrackpadInfo: Identifiable, Equatable {
    let id: UInt64
    let isBuiltIn: Bool
    let aspect: CGFloat

    var name: String { isBuiltIn ? "Trackpad intégré" : "Magic Trackpad (\(String(id, radix: 16).suffix(4)))" }
}

/// Lit les positions brutes des doigts. Les trames arrivent sur un thread de
/// MultitouchSupport ; elles sont ignorées sans allocation tant que `isGateOpen` est faux.
final class TrackpadReader {
    private struct Shared {
        var gateOpen = false
        var framesSeen: UInt64 = 0
        var target: UInt64?
        var devices: [UInt: TrackpadInfo] = [:]
    }

    private final class OpenDevices {
        let list: CFArray
        let pointers: [MultitouchBridge.Device]
        init(list: CFArray, pointers: [MultitouchBridge.Device]) {
            self.list = list
            self.pointers = pointers
        }
    }

    private let shared = OSAllocatedUnfairLock(initialState: Shared())
    private let onFrame: (TouchFrame) -> Void
    private var open: OpenDevices?
    private var notificationPort: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var pendingRescan: DispatchWorkItem?
    /// Appelé sur le thread principal quand la liste des trackpads change.
    var onDevicesChanged: (([TrackpadInfo]) -> Void)?

    private(set) var trackpads: [TrackpadInfo] = []

    init(onFrame: @escaping (TouchFrame) -> Void) { self.onFrame = onFrame }

    var isAvailable: Bool { MultitouchBridge.shared != nil }
    /// Vrai dès qu'au moins une trame tactile a été reçue : preuve que la lecture marche.
    var hasReceivedFrames: Bool { shared.withLock { $0.framesSeen > 0 } }

    /// Faux sans trackpad accessible, par exemple capot fermé sans Magic Trackpad : activer la
    /// surface figerait alors la souris pour rien.
    var hasUsableTrackpad: Bool {
        let (devices, target) = shared.withLock { (Array($0.devices.values), $0.target) }
        let candidates = devices.filter { target == nil || $0.id == target }
        return candidates.contains { !$0.isBuiltIn } || (!candidates.isEmpty && !Self.isLidClosed)
    }

    static var isLidClosed: Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)
        return state?.takeRetainedValue() as? Bool ?? false
    }

    func setGate(open: Bool) { shared.withLock { $0.gateOpen = open } }
    func setTarget(_ id: UInt64?) { shared.withLock { $0.target = id } }

    // MARK: Cycle de vie (thread principal)

    func start() {
        rescan()
        observeHotPlug()
    }

    func stop() {
        pendingRescan?.cancel()
        closeDevices()
        iterators.forEach { IOObjectRelease($0) }
        iterators.removeAll()
        if let notificationPort { IONotificationPortDestroy(notificationPort) }
        notificationPort = nil
    }

    /// À appeler au réveil : MultitouchSupport cesse parfois d'émettre après la veille.
    func scheduleRescan(after delay: TimeInterval = 1) {
        pendingRescan?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.rescan() }
        pendingRescan = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func rescan() {
        closeDevices()
        guard let bridge = MultitouchBridge.shared, let list = bridge.createList()?.takeRetainedValue() else { return }

        var pointers: [MultitouchBridge.Device] = []
        var infos: [UInt: TrackpadInfo] = [:]
        for index in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, index) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            var id: UInt64 = 0, family: Int32 = 0, width: Int32 = 0, height: Int32 = 0
            _ = bridge.deviceID(device, &id)
            _ = bridge.familyID(device, &family)
            _ = bridge.surface(device, &width, &height)
            // 112 et 113 : Magic Mouse. Une surface plus haute que large n'est pas un trackpad.
            guard family != 112, family != 113, height > 0, width > height else { continue }
            pointers.append(device)
            infos[UInt(bitPattern: device)] = TrackpadInfo(
                id: id, isBuiltIn: bridge.isBuiltIn(device), aspect: CGFloat(width) / CGFloat(height)
            )
        }

        let devices = infos
        shared.withLock { $0.devices = devices }
        open = OpenDevices(list: list, pointers: pointers)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for device in pointers {
            bridge.register(device, Self.callback, context)
            _ = bridge.start(device, 0)
        }
        trackpads = infos.values.sorted { ($0.isBuiltIn ? 0 : 1, $0.id) < ($1.isBuiltIn ? 0 : 1, $1.id) }
        onDevicesChanged?(trackpads)
    }

    private func closeDevices() {
        guard let bridge = MultitouchBridge.shared, let closing = open else { return }
        open = nil
        shared.withLock { $0.devices = [:] }
        for device in closing.pointers {
            bridge.unregister(device, Self.callback)
            _ = bridge.stop(device)
        }
        // Une trame peut encore être en vol : on ne libère les appareils qu'après un délai.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { withExtendedLifetime(closing) {} }
    }

    // MARK: Trames

    private static let callback: MultitouchBridge.FrameCallback = { device, touches, count, timestamp, _, context in
        guard let device, let context else { return }
        Unmanaged<TrackpadReader>.fromOpaque(context).takeUnretainedValue()
            .receive(device: device, touches: touches, count: Int(count), timestamp: timestamp)
    }

    private func receive(device: MultitouchBridge.Device, touches: UnsafeMutablePointer<MTTouch>?, count: Int, timestamp: Double) {
        let key = UInt(bitPattern: device)
        let info: TrackpadInfo? = shared.withLock { state in
            state.framesSeen &+= 1
            guard state.gateOpen, let info = state.devices[key] else { return nil }
            if let target = state.target, target != info.id { return nil }
            return info
        }
        guard let info else { return }

        var contacts: [TouchContact] = []
        if let touches {
            for touch in UnsafeBufferPointer(start: touches, count: count) where touch.state == 3 || touch.state == 4 {
                let position = touch.normalized.position
                contacts.append(TouchContact(
                    id: touch.identifier,
                    position: CGPoint(x: min(max(CGFloat(position.x), 0), 1), y: min(max(CGFloat(position.y), 0), 1))
                ))
            }
        }
        onFrame(TouchFrame(
            deviceID: info.id, timestamp: timestamp, receivedAt: DispatchTime.now().uptimeNanoseconds,
            aspect: info.aspect, contacts: contacts
        ))
    }

    // MARK: Branchement à chaud (Magic Trackpad)

    private func observeHotPlug() {
        guard notificationPort == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notificationPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let handler: IOServiceMatchingCallback = { context, iterator in
            TrackpadReader.drain(iterator)
            guard let context else { return }
            Unmanaged<TrackpadReader>.fromOpaque(context).takeUnretainedValue().scheduleRescan()
        }
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let result = IOServiceAddMatchingNotification(
                port, kind, IOServiceMatching("AppleMultitouchDevice"), handler, context, &iterator
            )
            if result == KERN_SUCCESS {
                Self.drain(iterator) // indispensable pour armer la notification
                iterators.append(iterator)
            }
        }
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }
}
