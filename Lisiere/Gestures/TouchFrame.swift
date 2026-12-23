import CoreGraphics
import Foundation

struct TouchContact: Equatable {
    let id: Int32
    /// 0...1 sur chaque axe, origine en bas à gauche.
    var position: CGPoint
}

struct TouchFrame {
    var deviceID: UInt64 = 0
    var timestamp: TimeInterval
    /// Horloge monotone (ns) à la réception, pour mesurer la latence interne.
    var receivedAt: UInt64 = 0
    /// Largeur / hauteur de la surface physique.
    var aspect: CGFloat = 1.6
    var contacts: [TouchContact]
}
