import CoreGraphics
import Foundation

enum GestureEvent: Equatable {
    case sliderBegan(PadSide)
    /// `delta` : fraction de la hauteur du curseur depuis la trame précédente.
    /// `position` : hauteur du doigt dans le curseur, 0...1.
    case sliderMoved(PadSide, delta: CGFloat, position: CGFloat)
    case sliderEnded(PadSide)
    case buttonDown(Int)
    case buttonCancelled(Int)
    case buttonPressed(Int)
    /// Tracé en cours, en coordonnées 0...1.
    case strokeChanged([CGPoint])
    case shape(GestureShape)
    case strokeUnknown
}

/// Transforme les trames tactiles en événements. Chaque doigt appartient à la zone où il
/// s'est posé jusqu'à ce qu'il se lève : déborder d'un curseur ne déclenche rien d'autre.
struct GestureEngine {
    private struct Key: Hashable { let device: UInt64; let id: Int32 }

    private struct Tracker {
        let zone: PadZone?
        let start: CGPoint
        let startTime: TimeInterval
        var last: CGPoint
        var isEngaged = false   // curseur : seuil franchi ; bouton : toujours valide
        var points: [CGPoint] = []
    }

    var layout = ZoneLayout()
    var recognizer = ShapeRecognizer()

    private static let sliderDeadZone: CGFloat = 0.012
    private static let buttonMaxDuration: TimeInterval = 0.8
    private static let buttonMaxTravel: CGFloat = 0.08
    private static let maxPoints = 1024

    private var trackers: [Key: Tracker] = [:]

    mutating func process(_ frame: TouchFrame) -> [GestureEvent] {
        var events: [GestureEvent] = []
        var seen = Set<Key>()
        for contact in frame.contacts {
            let key = Key(device: frame.deviceID, id: contact.id)
            seen.insert(key)
            if trackers[key] != nil {
                move(key, to: contact.position, events: &events)
            } else {
                begin(key, at: contact.position, time: frame.timestamp, events: &events)
            }
        }
        for key in trackers.keys.filter({ $0.device == frame.deviceID && !seen.contains($0) }) {
            let tracker = trackers.removeValue(forKey: key)!
            end(tracker, time: frame.timestamp, aspect: frame.aspect, events: &events)
        }
        return events
    }

    /// Fin de session. Avec `commit`, un tracé non levé est évalué : on peut relâcher
    /// la touche avant le doigt. Un bouton non levé n'est jamais déclenché.
    mutating func finish(commit: Bool, aspect: CGFloat) -> [GestureEvent] {
        var events: [GestureEvent] = []
        for tracker in trackers.values {
            switch tracker.zone {
            case .canvas where commit: end(tracker, time: tracker.startTime, aspect: aspect, events: &events)
            case .slider(let side) where tracker.isEngaged: events.append(.sliderEnded(side))
            case .button(let index) where tracker.isEngaged: events.append(.buttonCancelled(index))
            default: break
            }
        }
        trackers.removeAll()
        return events
    }

    private mutating func begin(_ key: Key, at point: CGPoint, time: TimeInterval, events: inout [GestureEvent]) {
        var zone = layout.zone(at: point)
        // Un seul doigt par zone : une paume ou un second doigt ne perturbe pas le premier.
        if let candidate = zone, trackers.values.contains(where: { $0.zone == candidate }) { zone = nil }
        var tracker = Tracker(zone: zone, start: point, startTime: time, last: point)
        if case .button(let index)? = zone {
            tracker.isEngaged = true
            events.append(.buttonDown(index))
        }
        if zone == .canvas { tracker.points = [point] }
        trackers[key] = tracker
    }

    private mutating func move(_ key: Key, to point: CGPoint, events: inout [GestureEvent]) {
        guard var tracker = trackers[key] else { return }
        defer { trackers[key] = tracker }
        switch tracker.zone {
        case .slider(let side)?:
            if !tracker.isEngaged {
                guard abs(point.y - tracker.start.y) > Self.sliderDeadZone else { return }
                tracker.isEngaged = true
                tracker.last = point
                events.append(.sliderBegan(side))
                return
            }
            guard point.y != tracker.last.y else { return }
            let height = layout.sliderHeight
            events.append(.sliderMoved(
                side, delta: (point.y - tracker.last.y) / height, position: min(max(point.y / height, 0), 1)
            ))
            tracker.last = point
        case .button(let index)?:
            guard tracker.isEngaged else { return }
            let travel = hypot(point.x - tracker.start.x, point.y - tracker.start.y)
            if travel > Self.buttonMaxTravel {
                tracker.isEngaged = false
                events.append(.buttonCancelled(index))
            }
        case .canvas?:
            guard hypot(point.x - tracker.last.x, point.y - tracker.last.y) > 0.004, tracker.points.count < Self.maxPoints else { return }
            tracker.points.append(point)
            tracker.last = point
            events.append(.strokeChanged(tracker.points))
        case nil: break
        }
    }

    private func end(_ tracker: Tracker, time: TimeInterval, aspect: CGFloat, events: inout [GestureEvent]) {
        switch tracker.zone {
        case .slider(let side)?:
            if tracker.isEngaged { events.append(.sliderEnded(side)) }
        case .button(let index)?:
            guard tracker.isEngaged else { return }
            events.append(time - tracker.startTime <= Self.buttonMaxDuration ? .buttonPressed(index) : .buttonCancelled(index))
        case .canvas?:
            let scaled = tracker.points.map { CGPoint(x: $0.x * aspect, y: $0.y) }
            guard ShapeRecognizer.length(scaled) >= ShapeRecognizer.minimumLength else {
                if tracker.points.count > 1 { events.append(.strokeChanged([])) }
                return
            }
            events.append(recognizer.recognize(scaled).map(GestureEvent.shape) ?? .strokeUnknown)
        case nil: break
        }
    }
}
