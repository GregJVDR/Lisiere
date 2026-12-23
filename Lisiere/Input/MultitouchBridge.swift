import CoreFoundation
import Foundation
import IOKit

/// Accès dynamique à MultitouchSupport.framework (API privée).
/// `load()` renvoie nil si un symbole manque : l'app le signale au lieu de planter.
struct MultitouchBridge {
    typealias Device = UnsafeMutableRawPointer
    typealias FrameCallback = @convention(c) (
        Device?, UnsafeMutablePointer<MTTouch>?, Int32, Double, Int32, UnsafeMutableRawPointer?
    ) -> Void

    let createList: @convention(c) () -> Unmanaged<CFArray>?
    let register: @convention(c) (Device, FrameCallback, UnsafeMutableRawPointer?) -> Void
    let unregister: @convention(c) (Device, FrameCallback) -> Void
    let start: @convention(c) (Device, Int32) -> Int32
    let stop: @convention(c) (Device) -> Int32
    let deviceID: @convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32
    let familyID: @convention(c) (Device, UnsafeMutablePointer<Int32>) -> Int32
    let isBuiltIn: @convention(c) (Device) -> Bool
    let surface: @convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    static let shared = load()

    private static func load() -> MultitouchBridge? {
        let library = DynamicLibrary("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport")
        guard
            let list = library.symbol("MTDeviceCreateList"),
            let register = library.symbol("MTRegisterContactFrameCallbackWithRefcon"),
            let unregister = library.symbol("MTUnregisterContactFrameCallback"),
            let start = library.symbol("MTDeviceStart"),
            let stop = library.symbol("MTDeviceStop"),
            let deviceID = library.symbol("MTDeviceGetDeviceID"),
            let familyID = library.symbol("MTDeviceGetFamilyID"),
            let builtIn = library.symbol("MTDeviceIsBuiltIn"),
            let surface = library.symbol("MTDeviceGetSensorSurfaceDimensions")
        else { return nil }
        return MultitouchBridge(
            createList: unsafeBitCast(list, to: (@convention(c) () -> Unmanaged<CFArray>?).self),
            register: unsafeBitCast(register, to: (@convention(c) (Device, FrameCallback, UnsafeMutableRawPointer?) -> Void).self),
            unregister: unsafeBitCast(unregister, to: (@convention(c) (Device, FrameCallback) -> Void).self),
            start: unsafeBitCast(start, to: (@convention(c) (Device, Int32) -> Int32).self),
            stop: unsafeBitCast(stop, to: (@convention(c) (Device) -> Int32).self),
            deviceID: unsafeBitCast(deviceID, to: (@convention(c) (Device, UnsafeMutablePointer<UInt64>) -> Int32).self),
            familyID: unsafeBitCast(familyID, to: (@convention(c) (Device, UnsafeMutablePointer<Int32>) -> Int32).self),
            isBuiltIn: unsafeBitCast(builtIn, to: (@convention(c) (Device) -> Bool).self),
            surface: unsafeBitCast(surface, to: (@convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
        )
    }
}

/// Petite enveloppe autour de dlopen/dlsym, commune à toutes les API privées.
struct DynamicLibrary {
    private let handle: UnsafeMutableRawPointer?

    init(_ path: String) { handle = dlopen(path, RTLD_NOW) }

    func symbol(_ name: String) -> UnsafeMutableRawPointer? {
        guard let handle else { return nil }
        return dlsym(handle, name)
    }
}
