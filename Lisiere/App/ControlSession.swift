import AppKit
import os

/// Relie les entrées, les gestes et les actions. Tout l'état vit sur `queue` ; seuls le HUD et
/// les actions AppKit passent par le thread principal.
final class ControlSession {
    private enum SliderValue { case loading, ready(Double), unavailable }

    private let queue = DispatchQueue(label: "local.lisiere.gestures", qos: .userInteractive)
    private let volumeQueue = DispatchQueue(label: "local.lisiere.volume", qos: .userInitiated)
    private let brightnessQueue = DispatchQueue(label: "local.lisiere.brightness", qos: .userInitiated)
    private lazy var writers: [SliderRole: LatestValueWriter] = [
        .volume: LatestValueWriter(queue: volumeQueue), .brightness: LatestValueWriter(queue: brightnessQueue),
    ]
    private let brightness = BrightnessController()
    private let suppressor = PointerSuppressor()
    private lazy var keyboard = KeyboardMonitor { [weak self] signal in
        self?.queue.async { self?.handle(signal) }
    }
    private(set) lazy var reader = TrackpadReader { [weak self] frame in
        self?.queue.async { self?.handle(frame) }
    }
    private let log = Logger(subsystem: "local.lisiere.app", category: "session")

    private var settings = AppSettings()
    private var machine = ActivationMachine()
    private var engine = GestureEngine()
    private var hud = HUDState()
    private var isHUDUpdateScheduled = false
    private var values: [PadSide: SliderValue] = [:]
    private var display = CGMainDisplayID()
    private var sessionID = 0
    private var timerID = 0
    private var watchdogIsReliable = false
    private var latency: (count: Int, total: UInt64, worst: UInt64) = (0, 0, 0)

    /// Appelés sur le thread principal.
    var onHUD: ((HUDState) -> Void)?
    var onActiveChanged: ((Bool) -> Void)?

    // MARK: Pilotage (thread principal)

    /// Renvoie faux si macOS refuse l'écoute, c'est-à-dire sans permission Accessibilité.
    func startInputs() -> Bool { suppressor.prepare() && keyboard.start() }

    func stopInputs() {
        keyboard.stop()
        queue.sync { perform(machine.forceStop()) }
        suppressor.invalidate()
    }

    func apply(_ new: AppSettings) {
        reader.setTarget(UInt64(new.trackpadID))
        queue.async { [self] in
            if new.trigger != settings.trigger || new.isEnabled != settings.isEnabled { perform(machine.forceStop()) }
            settings = new
            machine.config = .init(mode: new.trigger.mode, delay: new.trigger.delay, typingGuard: new.trigger.typingGuard)
            engine.layout = new.layout
            engine.recognizer.tolerance = new.shapeTolerance
            hud.layout = new.layout
            hud.buttons = new.buttons
            hud.sliderRoles = [.left: new.leftSlider, .right: new.rightSlider]
        }
    }

    func setNowPlaying(_ title: String?) {
        queue.async { [self] in
            hud.nowPlaying = title
            if machine.isActive { publish() }
        }
    }

    func interrupt() { queue.async { [self] in perform(machine.forceStop()) } }

    /// Dernier recours à la fermeture : ne jamais laisser le pointeur figé.
    func shutdown() {
        stopInputs()
        reader.stop()
    }

    // MARK: Activation

    private static let anyModifier: UInt64 = 0x207F // tous les NX_DEVICE*KEYMASK

    private func handle(_ signal: KeyboardSignal) {
        guard settings.isEnabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let key = settings.trigger.key
        switch signal {
        case .typing: perform(machine.interrupted(at: now, byTyping: true))
        case .modifier(let keyCode, let flags):
            let hasOtherModifier = flags & Self.anyModifier & ~key.deviceMask != 0
            if let isPressed = key.isPressed(keyCode: keyCode, flags: flags) {
                perform(isPressed ? machine.triggerDown(at: now) : machine.triggerUp())
            }
            if hasOtherModifier { perform(machine.interrupted(at: now, byTyping: false)) }
        }
    }

    private func perform(_ effects: [ActivationMachine.Effect]) {
        for effect in effects {
            switch effect {
            case .startTimer(let delay):
                timerID += 1
                let id = timerID
                queue.asyncAfter(deadline: .now() + delay) { [self] in
                    if id == timerID { perform(machine.timerFired()) }
                }
            case .cancelTimer: timerID += 1
            case .activate: activate()
            case .deactivate(let commit): deactivate(commit: commit)
            }
        }
    }

    private func activate() {
        // Un glisser-déposer en cours perdrait son « bouton relâché ».
        let isDragging = [CGMouseButton.left, .right, .center].contains {
            CGEventSource.buttonState(.combinedSessionState, button: $0)
        }
        guard !isDragging, reader.hasUsableTrackpad else {
            _ = machine.forceStop()
            return
        }
        sessionID += 1
        latency = (0, 0, 0)
        display = BrightnessController.displayUnderPointer()
        suppressor.freeze()
        reader.setGate(open: true)
        hud.isActive = true
        hud.fingers = []
        hud.stroke = []
        hud.strokeSucceeded = false
        hud.activeSlider = nil
        hud.pressedButton = nil
        hud.message = nil
        loadValues()
        publish()
        watchdogIsReliable = isTriggerPhysicallyDown
        scheduleWatchdog(sessionID)
        DispatchQueue.main.async { self.onActiveChanged?(true) }
    }

    private func deactivate(commit: Bool) {
        reader.setGate(open: false)
        handle(engine.finish(commit: commit, aspect: hud.aspect))
        suppressor.release()
        hud.isActive = false
        hud.fingers = []
        publish()
        if latency.count > 0 {
            let mean = Double(latency.total) / Double(latency.count) / 1e6, worst = Double(latency.worst) / 1e6
            log.info("Session : \(self.latency.count) trames, traitement moyen \(mean, format: .fixed(precision: 3)) ms, max \(worst, format: .fixed(precision: 3)) ms")
        }
        DispatchQueue.main.async { self.onActiveChanged?(false) }
    }

    /// Un champ de mot de passe peut masquer le relâchement de la touche : on vérifie l'état
    /// matériel, mais seulement si cette lecture s'est montrée fiable à l'activation.
    private func scheduleWatchdog(_ id: Int) {
        guard settings.trigger.mode == .hold else { return }
        queue.asyncAfter(deadline: .now() + 0.25) { [self] in
            guard id == sessionID, machine.isActive else { return }
            if watchdogIsReliable, !isTriggerPhysicallyDown {
                perform(machine.triggerUp())
            } else {
                scheduleWatchdog(id)
            }
        }
    }

    private var isTriggerPhysicallyDown: Bool {
        CGEventSource.keyState(.hidSystemState, key: CGKeyCode(settings.trigger.key.keyCode))
    }

    // MARK: Gestes

    private func handle(_ frame: TouchFrame) {
        guard machine.isActive else { return }
        hud.aspect = frame.aspect
        hud.fingers = frame.contacts.map(\.position)
        handle(engine.process(frame))
        publish()
        let elapsed = DispatchTime.now().uptimeNanoseconds - frame.receivedAt
        latency = (latency.count + 1, latency.total + elapsed, max(latency.worst, elapsed))
    }

    private func handle(_ events: [GestureEvent]) {
        for event in events {
            switch event {
            case .sliderBegan(let side):
                hud.activeSlider = side
                switch values[side] {
                case .ready(let value)?: hud.show(.value(settings.role(of: side), value))
                case .unavailable?: hud.show(.notice(unavailableText(settings.role(of: side))))
                case .loading?, nil: break
                }
            case .sliderMoved(let side, let delta, let position): moveSlider(side, delta: delta, position: position)
            case .sliderEnded(let side): if hud.activeSlider == side { hud.activeSlider = nil }
            case .buttonDown(let index): hud.pressedButton = index
            case .buttonCancelled(let index): if hud.pressedButton == index { hud.pressedButton = nil }
            case .buttonPressed(let index):
                hud.pressedButton = nil
                run(settings.buttons[index], gesture: nil)
            case .strokeChanged(let points):
                hud.stroke = points
                hud.strokeSucceeded = false
            case .shape(let shape):
                let binding = settings.action(for: shape)
                hud.strokeSucceeded = binding.kind != .none
                if binding.kind == .none { hud.stroke = [] }
                run(binding, gesture: shape)
            case .strokeUnknown: hud.stroke = []
            }
        }
    }

    private func moveSlider(_ side: PadSide, delta: CGFloat, position: CGFloat) {
        guard case .ready(let current)? = values[side] else { return }
        let target = settings.sliderMode == .absolute ? Double(position) : current + Double(delta) * settings.sliderSensitivity
        let value = min(max(target, 0), 1)
        let role = settings.role(of: side)
        hud.show(.value(role, value))
        guard value != current else { return }
        values[side] = .ready(value)
        hud.sliderValues[side] = value
        if value == 0 || value == 1 { feedback(.levelChange) }

        let display = display, brightness = brightness
        writers[role]?.submit {
            switch role {
            case .volume: VolumeController.write(value)
            case .brightness: brightness.write(value, to: display)
            }
        }
    }

    private func loadValues() {
        let id = sessionID, display = display
        for side in [PadSide.left, .right] {
            values[side] = .loading
            let role = settings.role(of: side)
            (role == .volume ? volumeQueue : brightnessQueue).async { [self] in
                let value = role == .volume ? VolumeController.read() : brightness.read(display)
                queue.async { [self] in
                    guard id == sessionID else { return }
                    values[side] = value.map(SliderValue.ready) ?? .unavailable
                    hud.sliderValues[side] = value
                    if value == nil, hud.activeSlider == side { hud.show(.notice(unavailableText(role))) }
                    publish()
                }
            }
        }
    }

    private func unavailableText(_ role: SliderRole) -> String {
        role == .volume ? "Volume non réglable sur cette sortie" : "Luminosité non réglable sur cet écran"
    }

    private func run(_ binding: ActionBinding, gesture: GestureShape?) {
        guard binding.kind != .none else { return }
        hud.show(.action(
            symbol: gesture == nil ? binding.kind.symbol : "checkmark.circle.fill", gesture: gesture?.label, title: binding.title
        ))
        feedback(.generic)
        DispatchQueue.main.async { ActionRunner.run(binding) }
    }

    private func feedback(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard settings.haptics else { return }
        DispatchQueue.main.async { NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now) }
    }

    /// Regroupe les mises à jour : au plus une en attente, toujours avec l'état le plus récent.
    private func publish() {
        guard !isHUDUpdateScheduled else { return }
        isHUDUpdateScheduled = true
        DispatchQueue.main.async { [self] in
            let state = queue.sync {
                isHUDUpdateScheduled = false
                return hud
            }
            onHUD?(state)
        }
    }
}
