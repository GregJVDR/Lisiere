import CoreGraphics
import Foundation

enum GestureShape: String, Codable, CaseIterable, Identifiable {
    case circle, swipeLeft, swipeRight, swipeUp, swipeDown, chevronUp, chevronDown

    var id: String { rawValue }

    var label: String {
        switch self {
        case .circle: "Cercle"
        case .swipeLeft: "Trait vers la gauche"
        case .swipeRight: "Trait vers la droite"
        case .swipeUp: "Trait vers le haut"
        case .swipeDown: "Trait vers le bas"
        case .chevronUp: "Chevron Λ"
        case .chevronDown: "Chevron V"
        }
    }

    var symbol: String {
        switch self {
        case .circle: "circle"
        case .swipeLeft: "arrow.left"
        case .swipeRight: "arrow.right"
        case .swipeUp: "arrow.up"
        case .swipeDown: "arrow.down"
        case .chevronUp: "chevron.up"
        case .chevronDown: "chevron.down"
        }
    }
}

/// Reconnaissance géométrique, sans apprentissage. Les points sont exprimés en hauteurs de
/// trackpad (x multiplié par le rapport largeur/hauteur) : un cercle physique reste un cercle.
struct ShapeRecognizer {
    /// 0 = strict, 1 = permissif.
    var tolerance: CGFloat = 0.5
    static let minimumLength: CGFloat = 0.18

    func recognize(_ raw: [CGPoint]) -> GestureShape? {
        let length = Self.length(raw)
        guard raw.count >= 4, length >= Self.minimumLength else { return nil }
        let points = Self.resample(raw, count: 64)
        return swipe(points, length: length) ?? circle(points) ?? chevron(points)
    }

    private func swipe(_ points: [CGPoint], length: CGFloat) -> GestureShape? {
        let dx = points.last!.x - points[0].x, dy = points.last!.y - points[0].y
        let chord = hypot(dx, dy)
        guard chord >= 0.2, chord / length > 0.95 - 0.1 * tolerance else { return nil }
        if abs(dx) > 2 * abs(dy) { return dx > 0 ? .swipeRight : .swipeLeft }
        if abs(dy) > 2 * abs(dx) { return dy > 0 ? .swipeUp : .swipeDown }
        return nil
    }

    private func circle(_ points: [CGPoint]) -> GestureShape? {
        let xs = points.map(\.x), ys = points.map(\.y)
        let width = xs.max()! - xs.min()!, height = ys.max()! - ys.min()!
        guard min(width, height) > 0.12, min(width, height) / max(width, height) > 0.65 - 0.3 * tolerance else { return nil }
        // Centre de la boîte englobante : contrairement au barycentre, il ne se décale pas
        // quand le tracé reste ouvert ou repasse sur lui-même.
        let center = CGPoint(x: xs.min()! + width / 2, y: ys.min()! + height / 2)
        let radii = points.map { hypot($0.x - center.x, $0.y - center.y) }
        let mean = radii.reduce(0, +) / CGFloat(radii.count)
        let deviation = sqrt(radii.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / CGFloat(radii.count))
        guard deviation / mean < 0.14 + 0.14 * tolerance else { return nil }

        var turn: CGFloat = 0
        for (a, b) in zip(points, points.dropFirst()) {
            var delta = atan2(b.y - center.y, b.x - center.x) - atan2(a.y - center.y, a.x - center.x)
            if delta > .pi { delta -= 2 * .pi }
            if delta < -.pi { delta += 2 * .pi }
            turn += delta
        }
        let turns = abs(turn) / (2 * .pi)
        return turns > 0.92 - 0.16 * tolerance && turns < 2.5 ? .circle : nil
    }

    private func chevron(_ points: [CGPoint]) -> GestureShape? {
        let start = points[0], end = points.last!
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        guard let corner = points.indices.max(by: { abs(points[$0].y - middle.y) < abs(points[$1].y - middle.y) }),
              corner > 12, corner < 52 else { return nil }
        let apex = points[corner]
        for leg in [Array(points[...corner]), Array(points[corner...])] {
            let chord = hypot(leg.last!.x - leg[0].x, leg.last!.y - leg[0].y)
            guard chord > 0.12, chord / Self.length(leg) > 0.93 - 0.1 * tolerance else { return nil }
        }
        let a = CGVector(dx: start.x - apex.x, dy: start.y - apex.y)
        let b = CGVector(dx: end.x - apex.x, dy: end.y - apex.y)
        guard a.dy * b.dy > 0, a.dx * b.dx < 0, min(abs(a.dy), abs(b.dy)) > 0.1 else { return nil }
        let cosine = (a.dx * b.dx + a.dy * b.dy) / (hypot(a.dx, a.dy) * hypot(b.dx, b.dy))
        let angle = acos(min(max(cosine, -1), 1)) * 180 / .pi
        guard angle > 20, angle < 125 else { return nil }
        return a.dy < 0 ? .chevronUp : .chevronDown
    }

    static func length(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// Rééchantillonne à pas constant, pour que la vitesse du doigt n'influe pas sur le résultat.
    static func resample(_ points: [CGPoint], count: Int) -> [CGPoint] {
        let step = length(points) / CGFloat(count - 1)
        guard step > 0 else { return points }
        var result = [points[0]], previous = points[0], travelled: CGFloat = 0
        for point in points.dropFirst() {
            var distance = hypot(point.x - previous.x, point.y - previous.y)
            while travelled + distance >= step, result.count < count - 1 {
                let ratio = (step - travelled) / distance
                previous = CGPoint(x: previous.x + ratio * (point.x - previous.x), y: previous.y + ratio * (point.y - previous.y))
                result.append(previous)
                distance = hypot(point.x - previous.x, point.y - previous.y)
                travelled = 0
            }
            travelled += distance
            previous = point
        }
        result.append(points.last!)
        return result
    }
}
