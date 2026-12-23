import Foundation

enum ActionKind: String, Codable, CaseIterable, Identifiable {
    case none
    case missionControl, appExpose, showDesktop
    case mediaPrevious, mediaPlayPause, mediaNext
    case toggleMute
    case openApp, runShortcut, keystroke

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "Aucune action"
        case .missionControl: "Mission Control"
        case .appExpose: "Fenêtres de l'app"
        case .showDesktop: "Afficher le bureau"
        case .mediaPrevious: "Précédent"
        case .mediaPlayPause: "Lecture/Pause"
        case .mediaNext: "Suivant"
        case .toggleMute: "Couper le son"
        case .openApp: "Ouvrir une app"
        case .runShortcut: "Lancer un raccourci (app Raccourcis)"
        case .keystroke: "Raccourci clavier"
        }
    }

    var symbol: String {
        switch self {
        case .none: "minus"
        case .missionControl: "rectangle.3.group"
        case .appExpose: "macwindow.on.rectangle"
        case .showDesktop: "menubar.dock.rectangle"
        case .mediaPrevious: "backward.fill"
        case .mediaPlayPause: "playpause.fill"
        case .mediaNext: "forward.fill"
        case .toggleMute: "speaker.slash.fill"
        case .openApp: "app"
        case .runShortcut: "square.stack.3d.up"
        case .keystroke: "keyboard"
        }
    }
}

/// Structure plate, pour que le JSON reste facile à écrire à la main.
struct ActionBinding: Codable, Equatable {
    var kind: ActionKind = .none
    /// Chemin de l'app (`openApp`) ou nom du raccourci (`runShortcut`).
    var argument = ""
    /// Code de touche virtuel et modificateurs (`keystroke`).
    var keyCode: UInt16 = 0
    var modifiers: UInt64 = 0
    /// Libellé lisible de la combinaison enregistrée.
    var keyLabel = ""

    init(_ kind: ActionKind = .none, argument: String = "") {
        self.kind = kind
        self.argument = argument
    }

    var title: String {
        switch kind {
        case .openApp where !argument.isEmpty: URL(fileURLWithPath: argument).deletingPathExtension().lastPathComponent
        case .runShortcut where !argument.isEmpty: argument
        case .keystroke where !keyLabel.isEmpty: keyLabel
        default: kind.label
        }
    }
}

enum SliderRole: String, Codable, CaseIterable, Identifiable {
    case brightness, volume
    var id: String { rawValue }
    var label: String { self == .brightness ? "Luminosité" : "Volume" }
    var symbol: String { self == .brightness ? "sun.max.fill" : "speaker.wave.2.fill" }
}
