import XCTest

final class GestureTests: XCTestCase {
    private let aspect: CGFloat = 1.625 // 12480 x 7680, trackpad intégré

    /// Joue un doigt le long de `path`, puis le lève.
    private func play(_ path: [CGPoint], engine: inout GestureEngine, step: TimeInterval = 0.008) -> [GestureEvent] {
        var events: [GestureEvent] = []
        for (index, point) in path.enumerated() {
            events += engine.process(TouchFrame(timestamp: Double(index) * step, aspect: aspect, contacts: [.init(id: 7, position: point)]))
        }
        return events + engine.process(TouchFrame(timestamp: Double(path.count) * step, aspect: aspect, contacts: []))
    }

    private func line(_ a: CGPoint, _ b: CGPoint, count: Int = 30) -> [CGPoint] {
        (0...count).map { let t = CGFloat($0) / CGFloat(count); return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
    }

    /// Cercle physique (en hauteurs de trackpad), avec ouverture, aplatissement et tremblement.
    private func circle(turns: Double = 1, squash: Double = 1, noise: Double = 0, clockwise: Bool = false, start: Double = 0) -> [CGPoint] {
        var random = SystemRandomNumberGenerator()
        return (0...80).map { index in
            let angle = start + Double(index) / 80 * 2 * .pi * turns * (clockwise ? -1 : 1)
            let radius = 0.22 + Double.random(in: -1...1, using: &random) * noise
            return CGPoint(x: 0.5 + radius * cos(angle) / aspect, y: 0.39 + radius * squash * sin(angle))
        }
    }

    private func shape(_ path: [CGPoint]) -> GestureShape? {
        var engine = GestureEngine()
        for case .shape(let shape) in play(path, engine: &engine) { return shape }
        return nil
    }

    func testZones() {
        let layout = ZoneLayout()
        XCTAssertEqual(layout.zone(at: CGPoint(x: 0.1, y: 0.95)), .button(0))
        XCTAssertEqual(layout.zone(at: CGPoint(x: 0.5, y: 0.95)), .button(1))
        XCTAssertEqual(layout.zone(at: CGPoint(x: 1, y: 1)), .button(2))
        XCTAssertEqual(layout.zone(at: CGPoint(x: 0.02, y: 0.4)), .slider(.left))
        XCTAssertEqual(layout.zone(at: CGPoint(x: 0.98, y: 0.4)), .slider(.right))
        XCTAssertEqual(layout.zone(at: CGPoint(x: 0.5, y: 0.4)), .canvas)
        for zone in layout.zones {
            let rect = layout.rect(for: zone)
            XCTAssertEqual(layout.zone(at: CGPoint(x: rect.midX, y: rect.midY)), zone)
        }
    }

    func testCircles() {
        XCTAssertEqual(shape(circle()), .circle)
        XCTAssertEqual(shape(circle(clockwise: true)), .circle)
        XCTAssertEqual(shape(circle(turns: 0.92)), .circle, "légèrement ouvert")
        XCTAssertEqual(shape(circle(turns: 1.3)), .circle, "repassé")
        XCTAssertEqual(shape(circle(squash: 0.75)), .circle, "aplati")
        for index in 0..<100 { XCTAssertEqual(shape(circle(noise: 0.012, start: Double(index))), .circle, "tremblé") }
    }

    func testNonCircles() {
        XCTAssertNil(shape(circle(turns: 0.6)), "arc")
        XCTAssertNil(shape(circle(squash: 0.3)), "ellipse très plate")
        let zigzag = line(CGPoint(x: 0.3, y: 0.2), CGPoint(x: 0.4, y: 0.6)) + line(CGPoint(x: 0.4, y: 0.6), CGPoint(x: 0.5, y: 0.2))
            + line(CGPoint(x: 0.5, y: 0.2), CGPoint(x: 0.6, y: 0.6))
        XCTAssertNil(shape(zigzag))
    }

    func testSwipesAndChevrons() {
        XCTAssertEqual(shape(line(CGPoint(x: 0.3, y: 0.4), CGPoint(x: 0.7, y: 0.42))), .swipeRight)
        XCTAssertEqual(shape(line(CGPoint(x: 0.7, y: 0.4), CGPoint(x: 0.3, y: 0.4))), .swipeLeft)
        XCTAssertEqual(shape(line(CGPoint(x: 0.5, y: 0.1), CGPoint(x: 0.5, y: 0.6))), .swipeUp)
        XCTAssertEqual(shape(line(CGPoint(x: 0.5, y: 0.6), CGPoint(x: 0.5, y: 0.1))), .swipeDown)
        let up = line(CGPoint(x: 0.35, y: 0.2), CGPoint(x: 0.5, y: 0.6)) + line(CGPoint(x: 0.5, y: 0.6), CGPoint(x: 0.65, y: 0.2))
        XCTAssertEqual(shape(up), .chevronUp)
        XCTAssertEqual(shape(up.map { CGPoint(x: $0.x, y: 0.8 - $0.y) }), .chevronDown)
    }

    func testRestingFingerDoesNothing() {
        var engine = GestureEngine()
        let jitter = (0..<200).map { CGPoint(x: 0.5 + ($0 % 2 == 0 ? 0.001 : 0), y: 0.4) }
        XCTAssertEqual(play(jitter, engine: &engine), [])
    }

    func testSliderSumsToTheTravelAndKeepsItsZone() {
        var engine = GestureEngine()
        // Le doigt part du bord droit et dérive vers le centre puis la barre du haut.
        let events = play(line(CGPoint(x: 0.97, y: 0.1), CGPoint(x: 0.7, y: 0.9), count: 100), engine: &engine)
        XCTAssertEqual(events.first, .sliderBegan(.right))
        XCTAssertEqual(events.last, .sliderEnded(.right))
        var total: CGFloat = 0
        for event in events.dropFirst().dropLast() {
            guard case .sliderMoved(.right, let delta, _) = event else { return XCTFail("\(event)") }
            total += delta
        }
        XCTAssertEqual(total, 0.8 / 0.78, accuracy: 0.03)
    }

    func testButtons() {
        var engine = GestureEngine()
        let tap = Array(repeating: CGPoint(x: 0.5, y: 0.9), count: 10)
        XCTAssertEqual(play(tap, engine: &engine), [.buttonDown(1), .buttonPressed(1)])
        XCTAssertEqual(play(tap, engine: &engine, step: 0.2), [.buttonDown(1), .buttonCancelled(1)], "appui trop long")
        let slide = line(CGPoint(x: 0.5, y: 0.9), CGPoint(x: 0.8, y: 0.9))
        XCTAssertEqual(play(slide, engine: &engine), [.buttonDown(1), .buttonCancelled(1)], "glissé")
    }

    func testReleasingTheKeyBeforeTheFinger() {
        for (commit, expected) in [(true, [GestureEvent.shape(.circle)]), (false, [])] {
            var engine = GestureEngine()
            for (index, point) in circle().enumerated() {
                _ = engine.process(TouchFrame(timestamp: Double(index) * 0.008, aspect: aspect, contacts: [.init(id: 1, position: point)]))
            }
            XCTAssertEqual(engine.finish(commit: commit, aspect: aspect), expected)
        }
    }

    func testSecondFingerInTheSameZoneIsIgnored() {
        var engine = GestureEngine()
        var events: [GestureEvent] = []
        for (index, point) in circle().enumerated() {
            events += engine.process(TouchFrame(timestamp: Double(index) * 0.008, aspect: aspect, contacts: [
                .init(id: 1, position: point), .init(id: 2, position: CGPoint(x: 0.3, y: 0.05)),
            ]))
        }
        events += engine.process(TouchFrame(timestamp: 1, aspect: aspect, contacts: []))
        XCTAssertEqual(events.last, .shape(.circle))
    }

    /// Le budget est de 16 ms ; le calcul d'une trame doit y être négligeable.
    func testFrameCostIsFarBelowBudget() {
        var engine = GestureEngine()
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<100 { _ = play(circle(), engine: &engine) }
        let perFrame = Double(DispatchTime.now().uptimeNanoseconds - start) / 8200 / 1e6
        print("Coût moyen par trame : \(perFrame) ms")
        XCTAssertLessThan(perFrame, 1)
    }
}
