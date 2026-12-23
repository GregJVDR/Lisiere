import CoreGraphics
import Foundation

/// Luminosité de l'écran sous le pointeur.
/// 1. DisplayServices (privé) : écran intégré, écrans Apple et écrans pilotés par macOS.
/// 2. DDC/CI : autres écrans externes, sur Apple Silicon seulement.
/// À utiliser depuis une seule file : DDC est lent et le cache n'est pas verrouillé.
final class BrightnessController {
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let canChange: CanChange?
    private let get: Get?
    private let set: Set?
    private var monitors: [CGDirectDisplayID: DDCMonitor] = [:]

    init() {
        let library = DynamicLibrary("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices")
        canChange = library.symbol("DisplayServicesCanChangeBrightness").map { unsafeBitCast($0, to: CanChange.self) }
        get = library.symbol("DisplayServicesGetBrightness").map { unsafeBitCast($0, to: Get.self) }
        set = library.symbol("DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Set.self) }
    }

    static func displayUnderPointer() -> CGDirectDisplayID {
        let location = CGEvent(source: nil)?.location ?? .zero
        var display = CGMainDisplayID(), count: UInt32 = 0
        CGGetDisplaysWithPoint(location, 1, &display, &count)
        return count > 0 ? display : CGMainDisplayID()
    }

    /// nil si l'écran ne se laisse pas piloter.
    func read(_ display: CGDirectDisplayID) -> Double? {
        if canChange?(display) == true, let get {
            var value: Float = 0
            if get(display, &value) == 0, value >= 0 { return Double(value) }
        }
        guard CGDisplayIsBuiltin(display) == 0 else { return nil }
        // Relu à chaque session : la correspondance change quand on rebranche un écran.
        let monitor = DDCMonitor(display: display)
        let value = monitor?.readBrightness()
        monitors[display] = value == nil ? nil : monitor
        return value
    }

    @discardableResult
    func write(_ value: Double, to display: CGDirectDisplayID) -> Bool {
        let clamped = min(max(value, 0), 1)
        if let monitor = monitors[display] { return monitor.writeBrightness(clamped) }
        guard canChange?(display) == true, let set else { return false }
        return set(display, Float(clamped)) == 0
    }

    func forgetMonitors() { monitors.removeAll() }
}
