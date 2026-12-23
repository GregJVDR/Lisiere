import CoreGraphics

enum PadSide: String, Codable, Hashable { case left, right }

enum PadZone: Equatable, Hashable {
    case button(Int)
    case slider(PadSide)
    case canvas
}

/// Découpage du trackpad, en fractions de sa surface.
struct ZoneLayout: Codable, Equatable {
    var topBarEnabled = true
    var topBarHeight = 0.22
    var leftEdgeEnabled = true
    var rightEdgeEnabled = true
    var edgeWidth = 0.11
    var canvasEnabled = true

    static let buttonCount = 3

    var sliderHeight: CGFloat { topBarEnabled ? 1 - topBarHeight : 1 }

    func zone(at point: CGPoint) -> PadZone? {
        if topBarEnabled, point.y >= 1 - topBarHeight {
            return .button(min(Int(point.x * CGFloat(Self.buttonCount)), Self.buttonCount - 1))
        }
        if leftEdgeEnabled, point.x <= edgeWidth { return .slider(.left) }
        if rightEdgeEnabled, point.x >= 1 - edgeWidth { return .slider(.right) }
        return canvasEnabled ? .canvas : nil
    }

    /// Rectangle de la zone, origine en bas à gauche.
    func rect(for zone: PadZone) -> CGRect {
        switch zone {
        case .button(let index):
            let width = 1 / CGFloat(Self.buttonCount)
            return CGRect(x: CGFloat(index) * width, y: 1 - topBarHeight, width: width, height: topBarHeight)
        case .slider(.left):
            return CGRect(x: 0, y: 0, width: edgeWidth, height: sliderHeight)
        case .slider(.right):
            return CGRect(x: 1 - edgeWidth, y: 0, width: edgeWidth, height: sliderHeight)
        case .canvas:
            let left = leftEdgeEnabled ? edgeWidth : 0
            let right = rightEdgeEnabled ? edgeWidth : 0
            return CGRect(x: left, y: 0, width: 1 - left - right, height: sliderHeight)
        }
    }

    var zones: [PadZone] {
        var result: [PadZone] = topBarEnabled ? (0..<Self.buttonCount).map(PadZone.button) : []
        if leftEdgeEnabled { result.append(.slider(.left)) }
        if canvasEnabled { result.append(.canvas) }
        if rightEdgeEnabled { result.append(.slider(.right)) }
        return result
    }
}
