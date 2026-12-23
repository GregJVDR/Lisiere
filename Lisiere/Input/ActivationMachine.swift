import Foundation

enum ActivationMode: String, Codable, CaseIterable, Identifiable {
    case hold, toggle
    var id: String { rawValue }
    var label: String { self == .hold ? "Maintenir la touche" : "Appuyer pour basculer" }
}

/// Logique pure d'activation : aucune dépendance système, donc testable avec une horloge fictive.
struct ActivationMachine {
    struct Config: Equatable {
        var mode: ActivationMode = .hold
        var delay: TimeInterval = 0.12
        var typingGuard: TimeInterval = 0.3
    }

    enum Effect: Equatable {
        case startTimer(TimeInterval)
        case cancelTimer
        case activate
        /// `commit` : fin normale, un tracé en cours est évalué. Sinon tout est abandonné.
        case deactivate(commit: Bool)
    }

    private enum State: Equatable { case idle, pending, active, blocked }

    var config = Config()
    private var state = State.idle
    private var togglePressIsClean = false
    private var lastTyping = -TimeInterval.infinity

    var isActive: Bool { state == .active }

    init(config: Config = Config()) { self.config = config }

    mutating func triggerDown(at now: TimeInterval) -> [Effect] {
        if config.mode == .toggle {
            togglePressIsClean = true
            return []
        }
        guard state == .idle else { return [] }
        // Juste après une frappe, on attend un peu plus : Option droite sert aussi à écrire { [ | etc.
        let delay = max(config.delay, config.typingGuard - (now - lastTyping))
        guard delay > 0 else {
            state = .active
            return [.activate]
        }
        state = .pending
        return [.startTimer(delay)]
    }

    mutating func triggerUp() -> [Effect] {
        if config.mode == .toggle {
            guard togglePressIsClean else { return [] }
            togglePressIsClean = false
            if state == .active {
                state = .idle
                return [.deactivate(commit: true)]
            }
            state = .active
            return [.activate]
        }
        defer { state = .idle }
        switch state {
        case .pending: return [.cancelTimer]
        case .active: return [.deactivate(commit: true)]
        case .idle, .blocked: return []
        }
    }

    mutating func timerFired() -> [Effect] {
        guard state == .pending else { return [] }
        state = .active
        return [.activate]
    }

    /// Une frappe ou un autre modificateur : l'utilisateur écrit, on rend la main.
    mutating func interrupted(at now: TimeInterval, byTyping: Bool) -> [Effect] {
        if byTyping { lastTyping = now }
        togglePressIsClean = false
        let next: State = config.mode == .hold ? .blocked : .idle
        switch state {
        case .pending: state = next; return [.cancelTimer]
        case .active: state = next; return [.deactivate(commit: false)]
        case .idle, .blocked: return []
        }
    }

    /// Refus d'activation (bouton de souris déjà enfoncé, veille, désactivation...).
    mutating func forceStop() -> [Effect] {
        defer { state = .idle; togglePressIsClean = false }
        switch state {
        case .pending: return [.cancelTimer]
        case .active: return [.deactivate(commit: false)]
        case .idle, .blocked: return []
        }
    }
}
