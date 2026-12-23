import AppKit

/// Simule les touches média du clavier. macOS les route vers l'app en cours de lecture.
/// MediaRemote n'est pas utilisé : depuis macOS 15.4, sa lecture exige un droit réservé à Apple.
enum MediaController {
    enum Key: Int { case playPause = 16, next = 17, previous = 18 } // NX_KEYTYPE_* (ev_keymap.h)

    static func press(_ key: Key) {
        for isDown in [true, false] {
            let state = isDown ? 0xA : 0xB
            let event = NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8, // NX_SUBTYPE_AUX_CONTROL_BUTTONS
                data1: key.rawValue << 16 | state << 8, data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

/// Titre en cours, d'après les notifications que Musique et Spotify diffusent elles-mêmes.
/// Les autres lecteurs (navigateur compris) ne publient rien d'accessible.
final class NowPlayingObserver {
    private(set) var title: String?
    private var tokens: [NSObjectProtocol] = []
    var onChange: ((String?) -> Void)?

    func start() {
        guard tokens.isEmpty else { return }
        for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
            tokens.append(DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] note in
                guard let self else { return }
                let state = note.userInfo?["Player State"] as? String
                let parts = [note.userInfo?["Name"] as? String, note.userInfo?["Artist"] as? String].compactMap { $0 }
                title = state == "Stopped" || parts.isEmpty ? nil : parts.joined(separator: " · ")
                onChange?(title)
            })
        }
    }

    func stop() {
        tokens.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        tokens.removeAll()
    }
}
