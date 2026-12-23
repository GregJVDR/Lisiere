import Carbon.HIToolbox
import CoreGraphics

/// Touche modificatrice qui active la surface de contrôle.
/// Les masques « device-dependent » viennent de IOKit/hidsystem/IOLLEvent.h. Ils distinguent
/// la gauche de la droite, contrairement à CGEventFlags.maskAlternate.
enum TriggerKey: String, Codable, CaseIterable, Identifiable {
    case rightOption, leftOption, rightCommand, rightControl, rightShift, function

    var id: String { rawValue }

    var keyCode: Int64 {
        switch self {
        case .rightOption: Int64(kVK_RightOption)
        case .leftOption: Int64(kVK_Option)
        case .rightCommand: Int64(kVK_RightCommand)
        case .rightControl: Int64(kVK_RightControl)
        case .rightShift: Int64(kVK_RightShift)
        case .function: Int64(kVK_Function)
        }
    }

    var deviceMask: UInt64 {
        switch self {
        case .rightOption: 0x40        // NX_DEVICERALTKEYMASK (et non NX_DEVICERCMDKEYMASK = 0x10)
        case .leftOption: 0x20         // NX_DEVICELALTKEYMASK
        case .rightCommand: 0x10       // NX_DEVICERCMDKEYMASK
        case .rightControl: 0x2000     // NX_DEVICERCTLKEYMASK
        case .rightShift: 0x04         // NX_DEVICERSHIFTKEYMASK
        case .function: CGEventFlags.maskSecondaryFn.rawValue
        }
    }

    var label: String {
        switch self {
        case .rightOption: "Option droite ⌥"
        case .leftOption: "Option gauche ⌥"
        case .rightCommand: "Commande droite ⌘"
        case .rightControl: "Contrôle droite ⌃"
        case .rightShift: "Majuscule droite ⇧"
        case .function: "Fn / Globe"
        }
    }

    /// nil si l'événement concerne une autre touche, sinon vrai quand la touche est enfoncée.
    func isPressed(keyCode: Int64, flags: UInt64) -> Bool? {
        guard keyCode == self.keyCode else { return nil }
        return flags & deviceMask != 0
    }
}
