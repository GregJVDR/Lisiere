import Foundation
import os

/// Réglages observables par l'interface, enregistrés en JSON dans UserDefaults.
final class SettingsStore: ObservableObject {
    static let key = "settings"

    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
            onChange?(settings)
        }
    }
    var onChange: ((AppSettings) -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: Self.key) else {
            settings = AppSettings()
            return
        }
        do { settings = try AppSettings(json: data) } catch {
            Logger(subsystem: "local.lisiere.app", category: "settings")
                .error("Réglages illisibles, valeurs par défaut utilisées : \(error.localizedDescription)")
            settings = AppSettings()
        }
    }

    private func save() {
        if let data = try? settings.jsonData() { defaults.set(data, forKey: Self.key) }
    }

    func exportJSON(to url: URL) throws { try settings.jsonData().write(to: url, options: .atomic) }
    func importJSON(from url: URL) throws { settings = try AppSettings(json: Data(contentsOf: url)) }
    func reset() { settings = AppSettings() }
}
