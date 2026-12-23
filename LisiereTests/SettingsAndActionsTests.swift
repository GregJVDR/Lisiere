import XCTest

final class SettingsAndActionsTests: XCTestCase {
    func testRoundTrip() throws {
        var settings = AppSettings()
        settings.trigger.key = .rightCommand
        settings.gestures["circle"] = ActionBinding(.openApp, argument: "/Applications/Safari.app")
        settings.trackpadID = "504403158265495719"
        XCTAssertEqual(try AppSettings(json: settings.jsonData()), settings)
    }

    func testPartialJSONKeepsDefaultsAndClampsValues() throws {
        let json = #"{"trigger":{"mode":"toggle"},"layout":{"edgeWidth":9},"buttons":[{"kind":"toggleMute"}],"gestures":{"swipeUp":{"kind":"showDesktop"}}}"#
        let settings = try AppSettings(json: Data(json.utf8))
        XCTAssertEqual(settings.trigger.mode, .toggle)
        XCTAssertEqual(settings.trigger.key, .rightOption)
        XCTAssertEqual(settings.layout.edgeWidth, 0.25)
        XCTAssertEqual(settings.buttons.map(\.kind), [.toggleMute, .none, .none])
        XCTAssertEqual(settings.action(for: .circle).kind, .missionControl)
        XCTAssertEqual(settings.action(for: .swipeUp).kind, .showDesktop)
    }

    func testInvalidJSONIsRejected() {
        XCTAssertThrowsError(try AppSettings(json: Data("[]".utf8)))
        XCTAssertThrowsError(try AppSettings(json: Data(#"{"trigger":{"key":"nope"}}"#.utf8)))
    }

    func testStorePersists() throws {
        let suite = "local.lisiere.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        SettingsStore(defaults: defaults).settings.sliderSensitivity = 2
        XCTAssertEqual(SettingsStore(defaults: defaults).settings.sliderSensitivity, 2)
    }

    func testDDCReplyParsing() {
        // Réponse réelle d'un moniteur : 75 sur 100.
        var reply: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x4B, 0x8B]
        XCTAssertEqual(DDCMonitor.parse(reply)?.current, 75)
        XCTAssertEqual(DDCMonitor.parse(reply)?.maximum, 100)
        reply[9] = 0x4C
        XCTAssertNil(DDCMonitor.parse(reply), "somme de contrôle fausse")
        XCTAssertNil(DDCMonitor.parse([UInt8](repeating: 0, count: 11)))
        XCTAssertEqual(DDCMonitor.port(inPath: "IOService:/a/dcpext1@9/x/dispext1:dcpav-service-epic:0/DCPAVServiceProxy"), "dispext1")
    }

    func testLatestValueWriterEndsOnTheLastValue() {
        let queue = DispatchQueue(label: "test")
        let writer = LatestValueWriter(queue: queue)
        var written: [Int] = []
        for value in 0...200 { writer.submit { usleep(1000); written.append(value) } }
        queue.sync {}
        XCTAssertEqual(written.last, 200)
        XCTAssertLessThan(written.count, 200, "les valeurs intermédiaires sont sautées")
    }

    func testPrivateSymbolsExistOnThisSystem() {
        XCTAssertNotNil(MultitouchBridge.shared)
    }
}
