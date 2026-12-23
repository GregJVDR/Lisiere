import Foundation

struct AppSettings: Codable, Equatable {
    enum SliderMode: String, Codable, CaseIterable, Identifiable {
        case relative, absolute
        var id: String { rawValue }
        var label: String { self == .relative ? "Relatif au point de départ" : "Suit la position du doigt" }
    }

    enum HUDPosition: String, Codable, CaseIterable, Identifiable {
        case bottomCenter, bottomRight, topRight
        var id: String { rawValue }
        var label: String {
            switch self {
            case .bottomCenter: "En bas au centre"
            case .bottomRight: "En bas à droite"
            case .topRight: "En haut à droite"
            }
        }
    }

    struct Trigger: Codable, Equatable {
        var key = TriggerKey.rightOption
        var mode = ActivationMode.hold
        var delay = 0.12
        var typingGuard = 0.3
    }

    struct HUD: Codable, Equatable {
        var enabled = true
        var showsPad = true
        var position = HUDPosition.bottomCenter
        var scale = 1.0
    }

    var isEnabled = true
    var trigger = Trigger()
    var layout = ZoneLayout()
    var sliderMode = SliderMode.relative
    var sliderSensitivity = 1.0
    var shapeTolerance = 0.5
    var haptics = true
    /// Identifiant du trackpad à écouter ; vide = tous.
    var trackpadID = ""
    var leftSlider = SliderRole.brightness
    var rightSlider = SliderRole.volume
    var buttons = [ActionBinding(.mediaPrevious), ActionBinding(.mediaPlayPause), ActionBinding(.mediaNext)]
    var gestures: [String: ActionBinding] = [GestureShape.circle.rawValue: ActionBinding(.missionControl)]
    var hud = HUD()

    func role(of side: PadSide) -> SliderRole { side == .left ? leftSlider : rightSlider }
    func action(for shape: GestureShape) -> ActionBinding { gestures[shape.rawValue] ?? ActionBinding() }

    /// Ramène des valeurs importées à des bornes utilisables.
    func sanitized() -> AppSettings {
        func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double { min(max(value, range.lowerBound), range.upperBound) }
        var result = self
        result.trigger.delay = clamp(trigger.delay, 0...1)
        result.trigger.typingGuard = clamp(trigger.typingGuard, 0...2)
        result.layout.topBarHeight = clamp(layout.topBarHeight, 0.1...0.4)
        result.layout.edgeWidth = clamp(layout.edgeWidth, 0.05...0.25)
        result.sliderSensitivity = clamp(sliderSensitivity, 0.25...3)
        result.shapeTolerance = clamp(shapeTolerance, 0...1)
        result.hud.scale = clamp(hud.scale, 0.6...1.6)
        result.buttons = Array((buttons + Array(repeating: ActionBinding(), count: ZoneLayout.buttonCount)).prefix(ZoneLayout.buttonCount))
        return result
    }

    // MARK: JSON

    func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Accepte un JSON partiel : les clés absentes gardent leur valeur par défaut. Les réglages
    /// survivent donc aux mises à jour, et un fichier écrit à la main peut rester court.
    init(json data: Data) throws {
        let defaults = try JSONSerialization.jsonObject(with: AppSettings().jsonData())
        let custom = try JSONSerialization.jsonObject(with: data)
        guard custom is [String: Any] else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "Le fichier ne contient pas un objet JSON."])
        }
        let binding = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ActionBinding()))
        let merged = Self.merge(defaults, custom, emptyBinding: binding)
        self = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: merged)).sanitized()
    }

    init() {}

    private static func merge(_ base: Any?, _ custom: Any, emptyBinding: Any) -> Any {
        if let custom = custom as? [String: Any] {
            // Une action est complétée par une action vide, jamais par l'action par défaut.
            let isBinding = custom["kind"] != nil
            let base = (isBinding ? emptyBinding as? [String: Any] : base as? [String: Any]) ?? [:]
            return base.merging(custom.map { ($0, merge(base[$0], $1, emptyBinding: emptyBinding)) }) { $1 }
        }
        if let custom = custom as? [Any] { return custom.map { merge(nil, $0, emptyBinding: emptyBinding) } }
        return custom
    }
}
