import XCTest

final class ActivationTests: XCTestCase {
    func testRightOptionIsDistinguishedFromLeftOptionAndRightCommand() {
        let key = TriggerKey.rightOption
        // Valeurs réelles : maskAlternate (0x80000) + bit propre à la touche physique.
        XCTAssertEqual(key.isPressed(keyCode: 0x3D, flags: 0x80040), true)
        XCTAssertEqual(key.isPressed(keyCode: 0x3D, flags: 0x100), false)
        XCTAssertNil(key.isPressed(keyCode: 0x3A, flags: 0x80020), "Option gauche")
        XCTAssertNil(key.isPressed(keyCode: 0x36, flags: 0x100010), "Commande droite")
        // Option gauche encore enfoncée au relâchement de la droite.
        XCTAssertEqual(key.isPressed(keyCode: 0x3D, flags: 0x80020), false)
    }

    func testHoldActivatesAfterDelayAndReleasesImmediately() {
        var machine = ActivationMachine()
        XCTAssertEqual(machine.triggerDown(at: 10), [.startTimer(0.12)])
        XCTAssertFalse(machine.isActive)
        XCTAssertEqual(machine.timerFired(), [.activate])
        XCTAssertEqual(machine.triggerUp(), [.deactivate(commit: true)])
        XCTAssertFalse(machine.isActive)
    }

    func testShortPressNeverActivates() {
        var machine = ActivationMachine()
        _ = machine.triggerDown(at: 10)
        XCTAssertEqual(machine.triggerUp(), [.cancelTimer])
        XCTAssertEqual(machine.timerFired(), [])
    }

    func testTypingASpecialCharacterCancelsUntilTheKeyIsReleased() {
        var machine = ActivationMachine()
        _ = machine.triggerDown(at: 10)
        XCTAssertEqual(machine.interrupted(at: 10.05, byTyping: true), [.cancelTimer])
        XCTAssertEqual(machine.triggerDown(at: 10.06), [])
        XCTAssertEqual(machine.triggerUp(), [])
        guard case .startTimer(let delay)? = machine.triggerDown(at: 10.1).first else { return XCTFail() }
        XCTAssertEqual(delay, 0.25, accuracy: 0.001, "la pause après frappe allonge le délai")
    }

    func testTypingDuringASessionAbandonsTheGesture() {
        var machine = ActivationMachine(config: .init(delay: 0, typingGuard: 0))
        XCTAssertEqual(machine.triggerDown(at: 1), [.activate])
        XCTAssertEqual(machine.interrupted(at: 2, byTyping: true), [.deactivate(commit: false)])
        XCTAssertEqual(machine.triggerUp(), [])
    }

    func testToggleModeIgnoresShortcuts() {
        var machine = ActivationMachine(config: .init(mode: .toggle))
        _ = machine.triggerDown(at: 1)
        _ = machine.interrupted(at: 1.1, byTyping: true)
        XCTAssertEqual(machine.triggerUp(), [], "Option + touche ne bascule pas")
        _ = machine.triggerDown(at: 2)
        XCTAssertEqual(machine.triggerUp(), [.activate])
        _ = machine.triggerDown(at: 3)
        XCTAssertEqual(machine.triggerUp(), [.deactivate(commit: true)])
    }

    func testForceStopReleasesFromEveryState() {
        var machine = ActivationMachine(config: .init(delay: 0, typingGuard: 0))
        _ = machine.triggerDown(at: 1)
        XCTAssertEqual(machine.forceStop(), [.deactivate(commit: false)])
        XCTAssertEqual(machine.forceStop(), [])
    }
}
