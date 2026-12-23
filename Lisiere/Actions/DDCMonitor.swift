import CoreGraphics
import Foundation
import IOKit

/// Commandes DDC/CI (VCP 0x10, luminosité) à travers IOAVService, API privée d'Apple Silicon.
final class DDCMonitor {
    private typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private typealias DisplayInfo = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    private static let ioKit = DynamicLibrary("/System/Library/Frameworks/IOKit.framework/IOKit")
    private static let coreDisplay = DynamicLibrary("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay")

    private let service: CFTypeRef
    private let readI2C: Transfer
    private let writeI2C: Transfer
    private var maximum = 100.0

    init?(display: CGDirectDisplayID) {
        guard
            let create = Self.ioKit.symbol("IOAVServiceCreateWithService"),
            let read = Self.ioKit.symbol("IOAVServiceReadI2C"),
            let write = Self.ioKit.symbol("IOAVServiceWriteI2C"),
            let port = Self.port(of: display),
            let service = Self.service(port: port, create: unsafeBitCast(create, to: Create.self))
        else { return nil }
        self.service = service
        readI2C = unsafeBitCast(read, to: Transfer.self)
        writeI2C = unsafeBitCast(write, to: Transfer.self)
    }

    func readBrightness() -> Double? {
        for _ in 0..<2 {
            var request: [UInt8] = [0x82, 0x01, 0x10, 0]
            request[3] = request[0..<3].reduce(0x6E ^ 0x51, ^)
            guard writeI2C(service, 0x37, 0x51, &request, 4) == KERN_SUCCESS else { continue }
            usleep(50_000) // délai imposé par la norme DDC/CI
            var reply = [UInt8](repeating: 0, count: 11)
            guard readI2C(service, 0x37, 0x51, &reply, 11) == KERN_SUCCESS, let values = Self.parse(reply) else { continue }
            maximum = values.maximum
            return values.current / values.maximum
        }
        return nil
    }

    func writeBrightness(_ value: Double) -> Bool {
        let level = UInt16((value * maximum).rounded())
        var packet: [UInt8] = [0x84, 0x03, 0x10, UInt8(level >> 8), UInt8(level & 0xFF), 0]
        packet[5] = packet[0..<5].reduce(0x6E ^ 0x51, ^)
        let result = writeI2C(service, 0x37, 0x51, &packet, 6)
        usleep(50_000)
        return result == KERN_SUCCESS
    }

    static func parse(_ reply: [UInt8]) -> (current: Double, maximum: Double)? {
        guard reply.count == 11, reply[2] == 0x02, reply[3] == 0, reply[4] == 0x10,
              reply[0..<10].reduce(0x50, ^) == reply[10] else { return nil }
        let maximum = Double(UInt16(reply[6]) << 8 | UInt16(reply[7]))
        let current = Double(UInt16(reply[8]) << 8 | UInt16(reply[9]))
        return maximum > 0 ? (min(current, maximum), maximum) : nil
    }

    /// Nom du port (« dispext1 ») : c'est le lien entre l'écran CoreGraphics et son service DDC.
    private static func port(of display: CGDirectDisplayID) -> String? {
        guard let symbol = coreDisplay.symbol("CoreDisplay_DisplayCreateInfoDictionary"),
              let info = unsafeBitCast(symbol, to: DisplayInfo.self)(display)?.takeRetainedValue() as? [String: Any],
              let path = info["IODisplayLocation"] as? String else { return nil }
        return port(inPath: path)
    }

    static func port(inPath path: String) -> String? {
        guard let range = path.range(of: #"dispext\d+"#, options: .regularExpression) else { return nil }
        return String(path[range])
    }

    private static func service(port: String, create: Create) -> CFTypeRef? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let path = IORegistryEntryCopyPath(entry, kIOServicePlane)?.takeRetainedValue() as String?,
                  self.port(inPath: path) == port else { continue }
            return create(nil, entry)?.takeRetainedValue()
        }
        return nil
    }
}
