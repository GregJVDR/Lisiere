import CoreGraphics
import Foundation

/// Tout ce que l'overlay affiche. Produit sur la file de gestes, copié vers le thread principal.
struct HUDState: Equatable {
    enum Message: Equatable {
        case value(SliderRole, Double)
        case action(symbol: String, gesture: String?, title: String)
        case notice(String)
    }

    var isActive = false
    var layout = ZoneLayout()
    var aspect: CGFloat = 1.6
    var sliderRoles: [PadSide: SliderRole] = [.left: .brightness, .right: .volume]
    var sliderValues: [PadSide: Double] = [:]
    var buttons = [ActionBinding(.mediaPrevious), ActionBinding(.mediaPlayPause), ActionBinding(.mediaNext)]
    var fingers: [CGPoint] = []
    var stroke: [CGPoint] = []
    var strokeSucceeded = false
    var activeSlider: PadSide?
    var pressedButton: Int?
    var nowPlaying: String?
    var message: Message?
    /// Incrémenté à chaque message, pour relancer le délai d'affichage même s'il est identique.
    var messageID = 0

    mutating func show(_ message: Message) {
        self.message = message
        messageID += 1
    }
}
